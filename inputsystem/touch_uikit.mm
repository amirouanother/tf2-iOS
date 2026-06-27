//========= Copyright Valve Corporation, All rights reserved. ============//
//
// Purpose: iOS UIKit touch implementation for inputsystem
//
//===========================================================================//

#include "inputsystem.h"
#include "tier1/convar.h"
#include "tier0/icommandline.h"
#include "tier2/tier2.h"

// NOTE: This has to be the last file included!
#include "tier0/memdbgon.h"

// Called from the iOS ViewController (main thread) to post touch events
// directly into the engine's input system. This bypasses SDL entirely
// for touch input on iOS.
extern "C" void iOS_TouchEvent( int eventType, int fingerId, float x, float y, float dx, float dy )
{
	CInputSystem *pInputSystem = static_cast<CInputSystem *>( g_pInputSystem );
	if ( pInputSystem )
	{
		pInputSystem->FingerEvent( eventType, fingerId, x, y, dx, dy );
	}
}
