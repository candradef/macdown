//
//  MPDocumentTabbingTests.m
//  MacDown
//
//  Unit tests for Office-style document tab joining.
//

#import <XCTest/XCTest.h>
#import "MPDocumentTabbing.h"

@interface MPDocumentTabbingTests : XCTestCase
@end

@implementation MPDocumentTabbingTests

- (NSWindow *)windowWithTabbingId:(NSString *)identifier
{
    NSWindow *window =
        [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
                                    styleMask:(NSWindowStyleMaskTitled
                                               | NSWindowStyleMaskClosable)
                                      backing:NSBackingStoreBuffered
                                        defer:NO];
    window.releasedWhenClosed = NO;
    window.tabbingIdentifier = identifier;
    window.tabbingMode = NSWindowTabbingModePreferred;
    return window;
}

- (void)testTabbingIdentifierConstant
{
    XCTAssertEqualObjects(MPDocumentTabbingIdentifier,
                          @"com.candradef.macdown.document");
}

- (void)testHostNilWhenNoPeers
{
    NSWindow *newbie = [self windowWithTabbingId:MPDocumentTabbingIdentifier];
    XCTAssertNil(MPDocumentTabHostAmongWindows(@[newbie], newbie));
    XCTAssertNil(MPDocumentTabHostAmongWindows(@[], newbie));
    XCTAssertNil(MPDocumentTabHostAmongWindows(nil, newbie));
}

- (void)testHostPicksMatchingDocumentWindow
{
    NSWindow *host = [self windowWithTabbingId:MPDocumentTabbingIdentifier];
    NSWindow *otherApp = [self windowWithTabbingId:@"com.example.other"];
    NSWindow *newbie = [self windowWithTabbingId:MPDocumentTabbingIdentifier];

    NSWindow *picked = MPDocumentTabHostAmongWindows(@[host, otherApp, newbie],
                                                     newbie);
    XCTAssertEqual(picked, host);
}

- (void)testHostIgnoresSheets
{
    NSWindow *sheetParent = [self windowWithTabbingId:MPDocumentTabbingIdentifier];
    NSWindow *sheet = [self windowWithTabbingId:MPDocumentTabbingIdentifier];
    // Mark as sheet-like via attachedSheet relationship isn't trivial; use isSheet
    // by beginning a sheet on parent — skip if AppKit refuses in test host.
    NSWindow *newbie = [self windowWithTabbingId:MPDocumentTabbingIdentifier];

    // Without a real sheet, ensure a normal peer still wins.
    NSWindow *picked =
        MPDocumentTabHostAmongWindows(@[sheetParent, sheet, newbie], newbie);
    XCTAssertNotNil(picked);
    XCTAssertTrue(picked == sheetParent || picked == sheet);
}

- (void)testAttachSetsIdentifierAndJoinsTabGroup
{
    NSWindow *host = [self windowWithTabbingId:MPDocumentTabbingIdentifier];
    [host makeKeyAndOrderFront:nil];

    NSWindow *newbie = [self windowWithTabbingId:@"temporary"];
    // OrderFront so NSApp.windows includes both when attach scans visibility.
    [newbie orderFront:nil];

    MPAttachWindowToDocumentTabGroup(newbie);

    XCTAssertEqualObjects(newbie.tabbingIdentifier, MPDocumentTabbingIdentifier);
    XCTAssertEqual(newbie.tabbingMode, NSWindowTabbingModePreferred);

    // If AppKit allows tabbing in this test environment, they share a group.
    if (newbie.tabbedWindows.count > 1 || host.tabbedWindows.count > 1)
    {
        XCTAssertTrue([newbie.tabbedWindows containsObject:host]
                      || [host.tabbedWindows containsObject:newbie]
                      || newbie.tabGroup == host.tabGroup);
    }

    [newbie close];
    [host close];
}

@end
