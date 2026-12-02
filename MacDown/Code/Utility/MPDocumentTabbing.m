//
//  MPDocumentTabbing.m
//  MacDown
//

#import "MPDocumentTabbing.h"

NSString * const MPDocumentTabbingIdentifier = @"com.candradef.macdown.document";

NSWindow *MPDocumentTabHostAmongWindows(NSArray<NSWindow *> *windows,
                                        NSWindow *newWindow)
{
    if (!windows.count || !newWindow)
        return nil;

    NSWindow *host = nil;
    for (NSWindow *other in windows)
    {
        if (other == newWindow)
            continue;
        if (other.isSheet)
            continue;
        // Allow non-visible hosts in unit tests; runtime path still filters.
        if (![other.tabbingIdentifier isEqualToString:MPDocumentTabbingIdentifier])
            continue;

        if (other.isKeyWindow)
            return other;
        if (!host)
            host = other;
    }
    return host;
}

void MPAttachWindowToDocumentTabGroup(NSWindow *window)
{
    if (!window)
        return;

    window.tabbingMode = NSWindowTabbingModePreferred;
    window.tabbingIdentifier = MPDocumentTabbingIdentifier;

    if (window.tabbedWindows.count > 1)
        return;

    NSMutableArray<NSWindow *> *candidates = [NSMutableArray array];
    for (NSWindow *other in [NSApp windows])
    {
        if (other == window || other.isSheet || !other.isVisible)
            continue;
        [candidates addObject:other];
    }

    NSWindow *host = MPDocumentTabHostAmongWindows(candidates, window);
    if (!host)
        return;

    [host addTabbedWindow:window ordered:NSWindowAbove];
    [window makeKeyAndOrderFront:nil];
}
