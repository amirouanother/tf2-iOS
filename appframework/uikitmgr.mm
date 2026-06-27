//========= Copyright Valve Corporation, All rights reserved. ============//
//
// Purpose: UIKit-based implementation of ILauncherMgr for iOS
//          Replaces SDL window/event/GL management with pure UIKit
//
//===========================================================================//

#if defined( IOS )

#include "uikitmgr.h"
#include "tier0/dbg.h"
#include "tier0/icommandline.h"
#include "tier0/vprof_telemetry.h"

#include "tier1/convar.h"

#include "togl/rendermechanism.h"

// NOTE: This has to be the last file included! (turned off below, since this is included like a header)
#include "tier0/memdbgon.h"

ConVar gl_blit_halfx( "gl_blit_halfx", "0" );
ConVar gl_blit_halfy( "gl_blit_halfy", "0" );
ConVar gl_swapdebug( "gl_swapdebug", "0");
ConVar gl_swaplimit( "gl_swaplimit", "0");
ConVar gl_swapinterval( "gl_swapinterval", "0");
ConVar gl_swaplimit_mt( "gl_swaplimit_mt", "3");
ConVar gl_disable_forced_vsync( "gl_disable_forced_vsync", "0" );
ConVar gl_swaptear( "gl_swaptear", "1" );
ConVar gl_finish( "gl_finish", "0" );

ConVar sdl_double_click_size( "sdl_double_click_size", "2" );
ConVar sdl_double_click_time( "sdl_double_click_time", "400" );

COpenGLEntryPoints *gGL = NULL;

void *VoidFnPtrLookup_GlMgr(const char *fn, bool &okay, const bool bRequired, void *fallback)
{
	void *retval = NULL;

	static void *s_glesLib = NULL;
	if ( !s_glesLib )
	{
		s_glesLib = dlopen("/System/Library/Frameworks/OpenGLES.framework/OpenGLES", RTLD_LAZY | RTLD_NOLOAD);
		if (!s_glesLib)
			s_glesLib = dlopen("/System/Library/Frameworks/OpenGLES.framework/OpenGLES", RTLD_LAZY);
	}

	if ( s_glesLib )
		retval = dlsym( s_glesLib, fn );

#if defined( USE_SDL )
	if ( !retval )
		retval = SDL_GL_GetProcAddress(fn);
#endif

	if ( !retval && fallback )
		retval = fallback;

	okay = (retval != NULL);

	if ( bRequired && !okay )
	{
		Error( "Could not find required OpenGL entry point '%s'! Either your video card is unsupported, or your OpenGL driver needs to be updated.\n", fn);
	}

	return retval;
}

// ---------------------------------------------------------------------------
// CUIKitMgr
// ---------------------------------------------------------------------------

ILauncherMgr *g_pLauncherMgr = NULL;

// Pending view/context from the iOS launcher (set before engine init)
static UIView *g_pendingView = nil;
static EAGLContext *g_pendingContext = nil;

void UIKitMgr_SetViewAndContext( UIView *view, EAGLContext *context )
{
	g_pendingView = view;
	g_pendingContext = context;
	if ( g_pLauncherMgr )
	{
		static_cast<CUIKitMgr *>( g_pLauncherMgr )->SetViewAndContext( view, context );
	}
}

void* CreateUIKitMgr()
{
	if ( g_pLauncherMgr == NULL )
	{
		g_pLauncherMgr = new CUIKitMgr();
	}
	// If view/context were set before mgr creation, apply them now
	if ( g_pendingView && g_pendingContext )
	{
		static_cast<CUIKitMgr *>( g_pLauncherMgr )->SetViewAndContext( g_pendingView, g_pendingContext );
	}
	return (void *)g_pLauncherMgr;
}

// Alias for launcher.cpp which expects CreateSDLMgr()
void* CreateSDLMgr()
{
	return CreateUIKitMgr();
}

CUIKitMgr::CUIKitMgr()
{
	m_View = nil;
	m_Layer = nil;
	m_GLContext = nil;
	m_bFullScreen = true;
	m_bForbidMouseGrab = true;
	m_bHasFocus = true;
	m_WindowWidth = 0;
	m_WindowHeight = 0;
	m_nMouseXDelta = 0;
	m_nMouseYDelta = 0;
	m_nWindowRefCount = 0;
	m_flPrevGLSwapWindowTime = 0.0;
}

CUIKitMgr::~CUIKitMgr()
{
}

void CUIKitMgr::SetViewAndContext( UIView *view, EAGLContext *context )
{
	m_View = view;
	m_GLContext = context;
	if ( view )
	{
		m_Layer = (CAEAGLLayer *)view.layer;
	}
}

// ---------------------------------------------------------------------------
// IAppSystem
// ---------------------------------------------------------------------------
bool CUIKitMgr::Connect( CreateInterfaceFn factory )
{
	return true;
}

void CUIKitMgr::Disconnect()
{
}

void *CUIKitMgr::QueryInterface( const char *pInterfaceName )
{
	if ( !Q_stricmp( pInterfaceName, SDLMGR_INTERFACE_VERSION ) )
		return this;
	return NULL;
}

InitReturnVal_t CUIKitMgr::Init()
{
	if ( m_View )
	{
		CGRect bounds = [m_View bounds];
		CGFloat scale = [[UIScreen mainScreen] scale];
		m_WindowWidth = (int)(bounds.size.width * scale);
		m_WindowHeight = (int)(bounds.size.height * scale);
	}

	m_bForbidMouseGrab = true;
	if ( !CommandLine()->FindParm("-nomousegrab") && CommandLine()->FindParm("-mousegrab") )
	{
		m_bForbidMouseGrab = false;
	}

	m_bHasFocus = true;
	m_nWindowRefCount = 0;
	m_nMouseXDelta = 0;
	m_nMouseYDelta = 0;

	Msg("UIKitMgr: Initialized (window %dx%d)\n", m_WindowWidth, m_WindowHeight);

	return INIT_OK;
}

void CUIKitMgr::Shutdown()
{
	if ( m_View )
	{
		DestroyGameWindow();
	}
}

// ---------------------------------------------------------------------------
// Window management
// ---------------------------------------------------------------------------
bool CUIKitMgr::CreateGameWindow( const char *pTitle, bool bWindowed, int width, int height )
{
	if ( !m_View )
	{
		Msg("UIKitMgr: No view set! Engine cannot create window.\n");
		return false;
	}

	if ( width <= 0 || height <= 0 )
	{
		uint defaultWidth = 0;
		uint defaultHeight = 0;
		uint defaultRefreshHz = 0;
		GetNativeDisplayInfo( -1, defaultWidth, defaultHeight, defaultRefreshHz );

		if ( defaultWidth == 0 ) defaultWidth = 1024;
		if ( defaultHeight == 0 ) defaultHeight = 768;

		width = m_WindowWidth ? m_WindowWidth : defaultWidth;
		height = m_WindowHeight ? m_WindowHeight : defaultHeight;
	}

	SizeWindow( width, height );

	Msg("UIKitMgr: CreateGameWindow %dx%d\n", width, height);

	return true;
}

void CUIKitMgr::DestroyGameWindow()
{
	if ( m_GLContext )
	{
		if ( [EAGLContext currentContext] == m_GLContext )
		{
			[EAGLContext setCurrentContext:nil];
		}
		m_GLContext = nil;
	}
	m_View = nil;
	m_Layer = nil;
	m_WindowWidth = 0;
	m_WindowHeight = 0;
}

void *CUIKitMgr::GetWindowRef()
{
	return (__bridge void *)m_View;
}

void CUIKitMgr::SetWindowFullScreen( bool bFullScreen, int nWidth, int nHeight )
{
	m_bFullScreen = bFullScreen;
	SizeWindow( nWidth, nHeight );
}

void CUIKitMgr::MoveWindow( int x, int y )
{
	// No-op on iOS - window position is fixed
}

void CUIKitMgr::SizeWindow( int width, int tall )
{
	m_WindowWidth = width;
	m_WindowHeight = tall;

	if ( m_View )
	{
		[m_View setNeedsLayout];
	}

#if defined( DX_TO_GL_ABSTRACTION )
	if ( gGL && gGL->glViewport )
	{
		gGL->glViewport(0, 0, (GLsizei) width, (GLsizei) tall);
		gGL->glScissor( 0, 0, (GLsizei) width, (GLsizei) tall );
	}
#endif
}

void CUIKitMgr::PumpWindowsMessageLoop()
{
	// On iOS, the main thread's run loop handles UIKit events.
	// Touch events are posted directly to CInputSystem via
	// the touch_uikit bridge from the ViewController.
}

void CUIKitMgr::SetApplicationIcon( const char *pchAppIconFile )
{
}

// ---------------------------------------------------------------------------
// Events (keyboard - for hardware keyboards on iPad)
// ---------------------------------------------------------------------------
void CUIKitMgr::PostEventToQueue( const CCocoaEvent &theEvent )
{
	AUTO_LOCK( m_EventMutex );
	m_Events.AddToTail( theEvent );
}

int CUIKitMgr::GetEvents( CCocoaEvent *pEvents, int nMaxEventsToReturn, bool debugEvents )
{
	AUTO_LOCK( m_EventMutex );

	int nEvents = 0;
	while ( m_Events.Count() > 0 && nEvents < nMaxEventsToReturn )
	{
		pEvents[nEvents] = m_Events[m_Events.Head()];
		m_Events.Remove( m_Events.Head() );
		nEvents++;
	}

	return nEvents;
}

void CUIKitMgr::SetCursorPosition( int x, int y )
{
}

void CUIKitMgr::GetMouseDelta( int &x, int &y, bool bIgnoreNextMouseDelta )
{
	x = m_nMouseXDelta;
	y = m_nMouseYDelta;

	if ( !bIgnoreNextMouseDelta )
	{
		m_nMouseXDelta = 0;
		m_nMouseYDelta = 0;
	}
}

void CUIKitMgr::WaitUntilUserInput( int msSleepTime )
{
	ThreadSleep( msSleepTime );
}

// ---------------------------------------------------------------------------
// Window refcount
// ---------------------------------------------------------------------------
void CUIKitMgr::IncWindowRefCount()
{
	m_nWindowRefCount++;
}

void CUIKitMgr::DecWindowRefCount()
{
	if ( m_nWindowRefCount > 0 )
		m_nWindowRefCount--;
	if ( m_nWindowRefCount == 0 )
	{
		DestroyGameWindow();
	}
}

// ---------------------------------------------------------------------------
// Display
// ---------------------------------------------------------------------------
void CUIKitMgr::GetNativeDisplayInfo( int nDisplay, uint &nWidth, uint &nHeight, uint &nRefreshHz )
{
	CGRect bounds = [[UIScreen mainScreen] nativeBounds];
	nWidth = (uint) bounds.size.width;
	nHeight = (uint) bounds.size.height;
	nRefreshHz = 60;
}

void CUIKitMgr::RenderedSize( uint &width, uint &height, bool set )
{
	if ( set )
	{
		m_WindowWidth = width;
		m_WindowHeight = height;
	}
	else
	{
		width = m_WindowWidth;
		height = m_WindowHeight;
	}
}

void CUIKitMgr::DisplayedSize( uint &width, uint &height )
{
	width = m_WindowWidth;
	height = m_WindowHeight;
}

// ---------------------------------------------------------------------------
// GL Context (OpenGL ES via EAGL)
// ---------------------------------------------------------------------------
#if defined( DX_TO_GL_ABSTRACTION )

PseudoGLContextPtr CUIKitMgr::GetMainContext()
{
	return (__bridge PseudoGLContextPtr)m_GLContext;
}

PseudoGLContextPtr CUIKitMgr::GetGLContextForWindow( void* windowref )
{
	return (__bridge PseudoGLContextPtr)m_GLContext;
}

PseudoGLContextPtr CUIKitMgr::CreateExtraContext()
{
	EAGLRenderingAPI api = m_GLContext ? [m_GLContext API] : kEAGLRenderingAPIOpenGLES3;
	EAGLContext *extraCtx = [[EAGLContext alloc] initWithAPI:api sharegroup:[m_GLContext sharegroup]];
	if ( !extraCtx )
	{
		api = kEAGLRenderingAPIOpenGLES2;
		extraCtx = [[EAGLContext alloc] initWithAPI:api sharegroup:[m_GLContext sharegroup]];
	}
	return (__bridge PseudoGLContextPtr)extraCtx;
}

void CUIKitMgr::DeleteContext( PseudoGLContextPtr hContext )
{
	EAGLContext *ctx = (__bridge_transfer EAGLContext *)hContext;
	if ( ctx != m_GLContext )
	{
		ctx = nil;
	}
}

bool CUIKitMgr::MakeContextCurrent( PseudoGLContextPtr hContext )
{
	EAGLContext *ctx = hContext ? (__bridge EAGLContext *)hContext : m_GLContext;
	if ( ctx )
	{
		return [EAGLContext setCurrentContext:ctx];
	}
	return false;
}

GLMDisplayDB *CUIKitMgr::GetDisplayDB( void )
{
	return NULL;
}

void CUIKitMgr::GetDesiredPixelFormatAttribsAndRendererInfo( uint **ptrOut, uint *countOut, GLMRendererInfoFields *rendInfoOut )
{
	static uint emptyAttribs[2] = { 0, 0 };
	*ptrOut = emptyAttribs;
	*countOut = 0;
	if ( rendInfoOut )
	{
		memset( rendInfoOut, 0, sizeof(*rendInfoOut) );
		rendInfoOut->m_vendor = GLMRendererInfoFields::eVendor_Apple;
	}
}

void CUIKitMgr::ShowPixels( CShowPixelsParams *params )
{
	TM_ZONE_DEFAULT( TOOLS, "ShowPixels" );

	if ( !m_GLContext || !m_View )
		return;

	[EAGLContext setCurrentContext:m_GLContext];
	[m_GLContext presentRenderbuffer:GL_RENDERBUFFER];

	CFastTimer tm;
	tm.Start();
	m_flPrevGLSwapWindowTime = tm.GetDurationInProgress().GetMillisecondsF();
}

#endif // DX_TO_GL_ABSTRACTION

// ---------------------------------------------------------------------------
// Misc
// ---------------------------------------------------------------------------
void CUIKitMgr::GetStackCrawl( CStackCrawlParams *params )
{
	params->m_nDepth = 0;
	params->m_nFrames = 0;
}

void CUIKitMgr::SetMouseVisible( bool bState )
{
}

void CUIKitMgr::SetMouseCursor( SDL_Cursor *hCursor )
{
}

void CUIKitMgr::OnFrameRendered()
{
}

void CUIKitMgr::SetGammaRamp( const uint16 *pRed, const uint16 *pGreen, const uint16 *pBlue )
{
}

#endif // defined( IOS )
