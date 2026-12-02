//
//  MPMainController.m
//  MacDown
//
//  Created by Tzu-ping Chung  on 7/06/2014.
//  Copyright (c) 2014 Tzu-ping Chung . All rights reserved.
//

#import "MPMainController.h"
#import <MASPreferences/MASPreferencesWindowController.h>
#import <Sparkle/SUUpdater.h>
#import "MPGlobals.h"
#import "MPUtilities.h"
#import "NSDocumentController+Document.h"
#import "NSUserDefaults+Suite.h"
#import "MPPreferences.h"
#import "MPGeneralPreferencesViewController.h"
#import "MPMarkdownPreferencesViewController.h"
#import "MPEditorPreferencesViewController.h"
#import "MPHtmlPreferencesViewController.h"
#import "MPTerminalPreferencesViewController.h"
#import "MPDocument.h"
#import "MFDocument.h"
#import "MFDocumentModel.h"
#import "MFMarkdownImporter.h"
#import "MFTemplateStore.h"


static NSString * const kMPTreatLastSeenStampKey = @"treatLastSeenStamp";


NS_INLINE void MPOpenBundledFile(NSString *resource, NSString *extension)
{
    NSURL *source = [[NSBundle mainBundle] URLForResource:resource
                                            withExtension:extension];
    NSString *filename = source.absoluteString.lastPathComponent;
    NSURL *target = [NSURL fileURLWithPathComponents:@[NSTemporaryDirectory(),
                                                       filename]];
    BOOL ok = NO;
    NSFileManager *manager = [NSFileManager defaultManager];
    [manager removeItemAtURL:target error:NULL];
    ok = [manager copyItemAtURL:source toURL:target error:NULL];

    if (!ok)
        return;
    NSDocumentController *c = [NSDocumentController sharedDocumentController];
    [c openDocumentWithContentsOfURL:target display:YES completionHandler:
     ^(NSDocument *document, BOOL wasOpen, NSError *error) {
         if (!document || wasOpen || error)
             return;
         // Only maximize standalone windows; resizing splits tabs apart.
         NSRect frame = [NSScreen mainScreen].visibleFrame;
         for (NSWindowController *wc in document.windowControllers)
         {
             NSWindow *window = wc.window;
             if (window.tabbedWindows.count > 1)
                 continue;
             [window setFrame:frame display:YES];
         }
     }];
}

NS_INLINE void treat()
{
    NSDictionary *info = MPGetDataMap(@"treats");
    NSString *name = info[@"name"];
    if (![NSUserName().lowercaseString hasPrefix:name]
            && ![NSFullUserName().lowercaseString hasPrefix:name])
        return;

    NSDictionary *data = info[@"data"];
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSCalendarUnit unit =
        NSCalendarUnitDay | NSCalendarUnitMonth | NSCalendarUnitYear;
    NSDateComponents *comps = [calendar components:unit fromDate:[NSDate date]];

    NSString *key =
        [NSString stringWithFormat:@"%02ld%02ld", comps.month, comps.day];
    if (!data[key])     // No matching treat.
        return;

    NSString *stamp = [NSString stringWithFormat:@"%ld%02ld%02ld",
                       comps.year, comps.month, comps.day];

    // User has seen this treat today.
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([[defaults objectForKey:kMPTreatLastSeenStampKey] isEqual:stamp])
        return;

    [defaults setObject:stamp forKey:kMPTreatLastSeenStampKey];
    NSArray *components = @[NSTemporaryDirectory(), key];
    NSURL *url = [NSURL fileURLWithPathComponents:components];
    [data[key] writeToURL:url atomically:NO];

    // Make sure this is opened last and immediately visible.
    NSDocumentController *c = [NSDocumentController sharedDocumentController];
    [[NSOperationQueue mainQueue] addOperationWithBlock:^{
        [c openDocumentWithContentsOfURL:url display:YES
                       completionHandler:MPDocumentOpenCompletionEmpty];
    }];
}


@interface MPMainController ()
@property (readonly) NSWindowController *preferencesWindowController;
@end


@implementation MPMainController

@synthesize preferencesWindowController = _preferencesWindowController;

- (void)applicationDidFinishLaunching:(NSNotification *)notification
{
    [NSWindow setAllowsAutomaticWindowTabbing:YES];
    [MFTemplateStore installSampleContractIfNeeded:NULL];
    [self installMyFormsMenuItems];

    // Using private API [WebCache setDisabled:YES] to disable WebView's cache
    id webCacheClass = (id)NSClassFromString(@"WebCache");
    if (webCacheClass) {
// Ignoring "undeclared selector" warning
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wundeclared-selector"
        BOOL setDisabledValue = YES;
        NSMethodSignature *signature = [webCacheClass methodSignatureForSelector:@selector(setDisabled:)];
        NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
        invocation.selector = @selector(setDisabled:);
        invocation.target = [webCacheClass class];
        [invocation setArgument:&setDisabledValue atIndex:2];
        [invocation invoke];
#pragma clang diagnostic pop
    }
    [[NSAppleEventManager sharedAppleEventManager]
        setEventHandler:self
            andSelector:@selector(openUrlSchemeAppleEvent:withReplyEvent:)
          forEventClass:kInternetEventClass andEventID:kAEGetURL];
}

// Open a file from a browser with url of the form :
// "x-macdown://open?url=file:///path/to/a/file&line=123&column=45"
- (void)openUrlSchemeAppleEvent:(NSAppleEventDescriptor *)event
                 withReplyEvent:(NSAppleEventDescriptor *)reply
{
    NSString *urlString = [[event paramDescriptorForKeyword:keyDirectObject] stringValue];
    if (!urlString) {
        return;
    }
    NSURL *url = [[NSURL alloc] initWithString:urlString];
    if (!url) {
        return;
    }
    NSURLComponents *urlComponents = [NSURLComponents componentsWithURL:url
                                                resolvingAgainstBaseURL:NO];
    if (!urlComponents) {
        return;
    }
    NSString *host = urlComponents.host;
    if (!host || ![host isEqualToString:@"open"]) {
        return;
    }
    NSArray *queryItems = urlComponents.queryItems;
    if (!queryItems) {
        return;
    }
    NSString *fileParam = [self valueForKey:@"url" fromQueryItems:queryItems];
    if (!fileParam) {
        return;
    }
    // FIXME: Could not figure out how to place the insertion point at a given
    // line and column.
    /* Unused */ NSString *lineParam = [self valueForKey:@"line"
                                          fromQueryItems:queryItems];
    /* Unused */ NSString *columnParam = [self valueForKey:@"column"
                                            fromQueryItems:queryItems];
    NSLog(@"%@:%@:%@", fileParam, lineParam, columnParam);

    NSURL *target = [NSURL URLWithString:fileParam];
    if (!target) {
        return;
    }
    NSDocumentController *c = [NSDocumentController sharedDocumentController];
    [c openDocumentWithContentsOfURL:target display:YES completionHandler:
     ^(NSDocument *document, BOOL wasOpen, NSError *error) {
         if (!document || wasOpen || error)
             return;
         // Only maximize standalone windows; resizing splits tabs apart.
         NSRect frame = [NSScreen mainScreen].visibleFrame;
         for (NSWindowController *wc in document.windowControllers)
         {
             NSWindow *window = wc.window;
             if (window.tabbedWindows.count > 1)
                 continue;
             [window setFrame:frame display:YES];
         }
     }];

}

- (NSString *)valueForKey:(NSString *)key fromQueryItems:(NSArray *)queryItems
{
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"name=%@", key];
    NSURLQueryItem *queryItem = [[queryItems filteredArrayUsingPredicate:predicate] firstObject];
    return queryItem.value;
}

- (MPPreferences *)preferences
{
    return [MPPreferences sharedInstance];
}

- (NSWindowController *)preferencesWindowController
{
    if (!_preferencesWindowController)
    {
        NSArray *vcs = @[
            [[MPGeneralPreferencesViewController alloc] init],
            [[MPMarkdownPreferencesViewController alloc] init],
            [[MPEditorPreferencesViewController alloc] init],
            [[MPHtmlPreferencesViewController alloc] init],
            [[MPTerminalPreferencesViewController alloc] init],
        ];
        NSString *title = NSLocalizedString(@"Preferences",
                                            @"Preferences window title.");

        typedef MASPreferencesWindowController WC;
        _preferencesWindowController =
            [[WC alloc] initWithViewControllers:vcs title:title];
    }
    return _preferencesWindowController;
}

- (IBAction)showPreferencesWindow:(id)sender
{
    [self.preferencesWindowController showWindow:nil];
}

- (IBAction)showHelp:(id)sender
{
    MPOpenBundledFile(@"help", @"md");
}

- (IBAction)showContributing:(id)sender
{
    MPOpenBundledFile(@"contribute", @"md");
}


#pragma mark - Override

- (instancetype)init
{
    self = [super init];
    if (!self)
        return self;

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(showFirstLaunchTips)
                   name:MPDidDetectFreshInstallationNotification
                 object:self.preferences];
    [self copyFiles];
    return self;
}


#pragma mark - NSApplicationDelegate

- (BOOL)applicationShouldOpenUntitledFile:(NSApplication *)sender
{
    if (self.preferences.filesToOpen.count || self.preferences.pipedContentFileToOpen)
        return NO;
    return !self.preferences.supressesUntitledDocumentOnLaunch;
}

- (void)applicationDidBecomeActive:(NSNotification *)notification
{
    [self openPendingPipedContent];
    [self openPendingFiles];
    treat();
}


#pragma mark - SUUpdaterDelegate

- (NSString *)feedURLStringForUpdater:(SUUpdater *)updater
{
    if (self.preferences.updateIncludesPreReleases)
        return [NSBundle mainBundle].infoDictionary[@"SUBetaFeedURL"];
    return [NSBundle mainBundle].infoDictionary[@"SUFeedURL"];
}


#pragma mark - MyForms

- (void)installMyFormsMenuItems
{
    NSMenu *fileMenu = nil;
    for (NSMenuItem *item in NSApp.mainMenu.itemArray) {
        if ([item.title isEqualToString:@"File"] || [item.title hasPrefix:@"File"]) {
            fileMenu = item.submenu;
            break;
        }
    }
    if (!fileMenu)
        return;

    NSMenuItem *newForm = [[NSMenuItem alloc] initWithTitle:@"New Form"
                                                     action:@selector(newMyFormsDocument:)
                                              keyEquivalent:@"n"];
    newForm.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
    newForm.target = self;

    NSMenuItem *fromTemplate = [[NSMenuItem alloc] initWithTitle:@"New from Template…"
                                                          action:@selector(newFromTemplate:)
                                                   keyEquivalent:@"n"];
    fromTemplate.keyEquivalentModifierMask =
        NSEventModifierFlagCommand | NSEventModifierFlagShift | NSEventModifierFlagOption;
    fromTemplate.target = self;

    NSMenuItem *newMarkdown = [[NSMenuItem alloc] initWithTitle:@"New Markdown Document"
                                                         action:@selector(newMarkdownDocument:)
                                                  keyEquivalent:@""];
    newMarkdown.target = self;

    NSMenuItem *mdToForm = [[NSMenuItem alloc] initWithTitle:@"Convert Markdown to Form…"
                                                      action:@selector(convertMarkdownFileToForm:)
                                               keyEquivalent:@"e"];
    mdToForm.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
    mdToForm.target = self;

    NSMenuItem *frontToForm = [[NSMenuItem alloc] initWithTitle:@"Convert Front Markdown to Form"
                                                         action:@selector(convertFrontMarkdownToForm:)
                                                  keyEquivalent:@""];
    frontToForm.target = self;

    // Insert after the first New item if present
    NSInteger insertAt = 0;
    for (NSInteger i = 0; i < fileMenu.numberOfItems; i++) {
        NSMenuItem *it = [fileMenu itemAtIndex:i];
        if (it.action == @selector(newDocument:)) {
            insertAt = i + 1;
            break;
        }
    }
    [fileMenu insertItem:newForm atIndex:insertAt];
    [fileMenu insertItem:fromTemplate atIndex:insertAt + 1];
    [fileMenu insertItem:newMarkdown atIndex:insertAt + 2];
    [fileMenu insertItem:[NSMenuItem separatorItem] atIndex:insertAt + 3];
    [fileMenu insertItem:mdToForm atIndex:insertAt + 4];
    [fileMenu insertItem:frontToForm atIndex:insertAt + 5];
    [fileMenu insertItem:[NSMenuItem separatorItem] atIndex:insertAt + 6];
}

- (IBAction)newMyFormsDocument:(id)sender
{
    NSError *error = nil;
    [[NSDocumentController sharedDocumentController]
        openUntitledDocumentAndDisplay:YES error:&error];
    // Default type is MFDocument via Info.plist ordering
    if (error)
        NSLog(@"New Form failed: %@", error);
}

- (IBAction)newMarkdownDocument:(id)sender
{
    NSError *error = nil;
    MPDocument *doc = [[NSDocumentController sharedDocumentController]
        makeUntitledDocumentOfType:@"net.daringfireball.markdown" error:&error];
    if (doc) {
        [[NSDocumentController sharedDocumentController] addDocument:doc];
        [doc makeWindowControllers];
        [doc showWindows];
    } else if (error) {
        NSLog(@"New Markdown failed: %@", error);
    }
}

- (IBAction)convertMarkdownFileToForm:(id)sender
{
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedFileTypes = @[@"md", @"markdown", @"txt"];
    panel.allowsMultipleSelection = NO;
    panel.message = @"Choose a Markdown file to open as an editable MyForms document.";
    if ([panel runModal] != NSModalResponseOK)
        return;
    NSError *error = nil;
    MFDocumentModel *model =
        [MFMarkdownImporter modelWithContentsOfMarkdownURL:panel.URL error:&error];
    if (!model) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Could not convert Markdown";
        alert.informativeText = error.localizedDescription ?: @"Unknown error";
        [alert runModal];
        return;
    }
    [MFDocument openDocumentWithModel:model];
}

- (IBAction)convertFrontMarkdownToForm:(id)sender
{
    NSDocument *current = NSDocumentController.sharedDocumentController.currentDocument;
    if (![current isKindOfClass:[MPDocument class]]) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"No Markdown document in front";
        alert.informativeText = @"Open a .md file first, or use File → Convert Markdown to Form…";
        [alert runModal];
        return;
    }
    MPDocument *mdDoc = (MPDocument *)current;
    NSString *title = mdDoc.displayName.stringByDeletingPathExtension ?: @"Converted Form";
    MFDocumentModel *model =
        [MFMarkdownImporter modelFromMarkdown:mdDoc.markdown title:title];
    [MFDocument openDocumentWithModel:model];
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem
{
    if (menuItem.action == @selector(convertFrontMarkdownToForm:)) {
        return [NSDocumentController.sharedDocumentController.currentDocument
                isKindOfClass:[MPDocument class]];
    }
    return YES;
}

- (IBAction)newFromTemplate:(id)sender
{
    NSArray<NSURL *> *templates = [MFTemplateStore availableTemplateURLs];
    if (!templates.count) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"No templates found";
        alert.informativeText = @"Create a form in Design mode and save it as a template first.";
        [alert runModal];
        return;
    }

    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"New from Template";
    alert.informativeText = @"Choose a canned form/contract to fill out.";
    [alert addButtonWithTitle:@"Open"];
    [alert addButtonWithTitle:@"Cancel"];
    NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 320, 26) pullsDown:NO];
    for (NSURL *url in templates)
        [popup addItemWithTitle:url.lastPathComponent];
    alert.accessoryView = popup;
    if ([alert runModal] != NSAlertFirstButtonReturn)
        return;

    NSURL *chosen = templates[(NSUInteger)popup.indexOfSelectedItem];
    [[NSDocumentController sharedDocumentController]
        openDocumentWithContentsOfURL:chosen display:YES completionHandler:
     ^(NSDocument *document, BOOL documentWasAlreadyOpen, NSError *error) {
         if (![document isKindOfClass:[MFDocument class]])
             return;
         MFDocument *form = (MFDocument *)document;
         form.formModel.isTemplate = YES;
         form.editingMode = MFDocumentModeFill;
         form.formModel.preferredMode = MFDocumentModeFill;
     }];
}

#pragma mark - Private

- (void)copyFiles
{
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *root = MPDataDirectory(nil);
    if (![manager fileExistsAtPath:root])
    {
        [manager createDirectoryAtPath:root
           withIntermediateDirectories:YES attributes:nil error:NULL];
    }

    NSBundle *bundle = [NSBundle mainBundle];
    for (NSString *key in @[kMPStylesDirectoryName, kMPThemesDirectoryName])
    {
        NSURL *dirSource = [bundle URLForResource:key withExtension:@""];
        NSURL *dirTarget = [NSURL fileURLWithPath:MPDataDirectory(key)];

        // If the directory doesn't exist, just copy the whole thing.
        if (![manager fileExistsAtPath:dirTarget.path])
        {
            [manager copyItemAtURL:dirSource toURL:dirTarget error:NULL];
            continue;
        }

        // Check for existence of each file and copy if it's not there.
        NSArray *contents = [manager contentsOfDirectoryAtURL:dirSource
                                   includingPropertiesForKeys:nil options:0
                                                        error:NULL];
        for (NSURL *fileSource in contents)
        {
            NSString *name = fileSource.lastPathComponent;
            NSURL *fileTarget = [dirTarget URLByAppendingPathComponent:name];
            if (![manager fileExistsAtPath:fileTarget.path])
                [manager copyItemAtURL:fileSource toURL:fileTarget error:NULL];
        }
    }
}

- (void)openPendingFiles
{
    NSDocumentController *c = [NSDocumentController sharedDocumentController];

    for (NSString *path in self.preferences.filesToOpen)
    {
        NSURL *url = [NSURL fileURLWithPath:path];
        if ([url checkResourceIsReachableAndReturnError:NULL])
        {
            [c openDocumentWithContentsOfURL:url display:YES
                           completionHandler:MPDocumentOpenCompletionEmpty];
        }
        else
        {
            [c createNewEmptyDocumentForURL:url display:YES error:NULL];
        }
    }

    self.preferences.filesToOpen = nil;
    [self.preferences synchronize];
}

- (void)openPendingPipedContent {
    NSDocumentController *c = [NSDocumentController sharedDocumentController];

    if (self.preferences.pipedContentFileToOpen) {
        NSURL *pipedContentFileToOpenURL = [NSURL fileURLWithPath:self.preferences.pipedContentFileToOpen];
        NSError *readPipedContentError;
        NSString *pipedContentString = [NSString stringWithContentsOfURL:pipedContentFileToOpenURL encoding:NSUTF8StringEncoding error:&readPipedContentError];

        NSError *openDocumentError;
        MPDocument *document = (MPDocument *)[c openUntitledDocumentAndDisplay:YES error:&openDocumentError];

        if (document && openDocumentError == nil && readPipedContentError == nil) {
            document.markdown = pipedContentString;
        }

        self.preferences.pipedContentFileToOpen = nil;
        [self.preferences synchronize];
    }
}


#pragma mark - Notification handler

- (void)showFirstLaunchTips
{
    [self showHelp:nil];
    [self showContributing:nil];
}


@end
