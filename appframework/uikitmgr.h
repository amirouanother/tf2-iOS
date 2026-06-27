#ifndef UIKITMGR_H
#define UIKITMGR_H

#if defined( IOS )

#include "appframework/ilaunchermgr.h"

#import <UIKit/UIKit.h>
#import <OpenGLES/EAGL.h>
#import <OpenGLES/EAGLDrawable.h>
#import <QuartzCore/CAEAGLLayer.h>

#include "tier0/threadtools.h"

class CUIKitMgr : public ILauncherMgr
{
public:
	CUIKitMgr();
	virtual ~CUIKitMgr();

	// IAppSystem
	virtual bool Connect( CreateInterfaceFn factory );
	virtual void Disconnect();
	virtual void *QueryInterface( const char *pInterfaceName );
	virtual InitReturnVal_t Init();
	virtual void Shutdown();

	// Window management
	virtual bool CreateGameWindow( const char *pTitle, bool bWindowed, int width, int height );
	virtual void DestroyGameWindow();
	virtual void *GetWindowRef();
	virtual void SetWindowFullScreen( bool bFullScreen, int nWidth, int nHeight );
	virtual bool IsWindowFullScreen() { return m_bFullScreen; }
	virtual void MoveWindow( int x, int y );
	virtual void SizeWindow( int width, int tall );
	virtual void PumpWindowsMessageLoop();
	virtual void SetApplicationIcon( const char *pchAppIconFile );

	// Events
	virtual int GetEvents( CCocoaEvent *pEvents, int nMaxEventsToReturn, bool debugEvents = false );
	virtual void SetCursorPosition( int x, int y );
	virtual void GetMouseDelta( int &x, int &y, bool bIgnoreNextMouseDelta = false );
	virtual void WaitUntilUserInput( int msSleepTime );

	// Window refcount
	virtual void IncWindowRefCount();
	virtual void DecWindowRefCount();

	// Display
	virtual void GetNativeDisplayInfo( int nDisplay, uint &nWidth, uint &nHeight, uint &nRefreshHz );
	virtual void RenderedSize( uint &width, uint &height, bool set );
	virtual void DisplayedSize( uint &width, uint &height );

	// GL Context (OpenGL ES via EAGL)
#if defined( DX_TO_GL_ABSTRACTION )
	virtual PseudoGLContextPtr GetMainContext();
	virtual PseudoGLContextPtr GetGLContextForWindow( void* windowref );
	virtual PseudoGLContextPtr CreateExtraContext();
	virtual void DeleteContext( PseudoGLContextPtr hContext );
	virtual bool MakeContextCurrent( PseudoGLContextPtr hContext );
	virtual GLMDisplayDB *GetDisplayDB( void );
	virtual void GetDesiredPixelFormatAttribsAndRendererInfo( uint **ptrOut, uint *countOut, GLMRendererInfoFields *rendInfoOut );
	virtual void ShowPixels( CShowPixelsParams *params );
#endif

	// Misc
	virtual void GetStackCrawl( CStackCrawlParams *params );
	virtual void SetMouseVisible( bool bState );
	virtual void SetMouseCursor( SDL_Cursor *hCursor );
	virtual void SetForbidMouseGrab( bool bForbidMouseGrab ) { m_bForbidMouseGrab = bForbidMouseGrab; }
	virtual void OnFrameRendered();
	virtual void SetGammaRamp( const uint16 *pRed, const uint16 *pGreen, const uint16 *pBlue );
	virtual double GetPrevGLSwapWindowTime() { return m_flPrevGLSwapWindowTime; }

	// iOS-specific: set the view/context from the launcher
	void SetViewAndContext( UIView *view, EAGLContext *context );

private:
	void PostEventToQueue( const CCocoaEvent &theEvent );

	UIView *m_View;
	CAEAGLLayer *m_Layer;
	EAGLContext *m_GLContext;
	bool m_bFullScreen;
	bool m_bForbidMouseGrab;
	bool m_bHasFocus;

	int m_WindowWidth;
	int m_WindowHeight;

	int m_nMouseXDelta;
	int m_nMouseYDelta;

	uint m_nWindowRefCount;

	double m_flPrevGLSwapWindowTime;

	CThreadMutex m_EventMutex;
	CUtlLinkedList<CCocoaEvent,int> m_Events;
};

// C functions callable from the iOS launcher (Objective-C without C++ headers)
void UIKitMgr_SetViewAndContext( UIView *view, EAGLContext *context );

#endif // defined( IOS )
#endif // UIKITMGR_H
