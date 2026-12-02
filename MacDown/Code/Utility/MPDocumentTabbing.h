//
//  MPDocumentTabbing.h
//  MacDown
//
//  Office-style document window tabs.
//

#import <Cocoa/Cocoa.h>

/** Shared tabbing id so document windows join one tab group. */
FOUNDATION_EXPORT NSString * const MPDocumentTabbingIdentifier;

/**
 * Pick which existing window should host `newWindow` as a tab.
 * Prefers the key document window; otherwise the first matching visible document window.
 * Returns nil if nothing suitable (caller leaves `newWindow` standalone).
 */
NSWindow *MPDocumentTabHostAmongWindows(NSArray<NSWindow *> *windows,
                                        NSWindow *newWindow);

/**
 * Configure tabbing on `window` and join an existing document tab group when possible.
 * Forces tabs even when System Settings Prefer tabs is Never.
 */
void MPAttachWindowToDocumentTabGroup(NSWindow *window);
