#import "MFDocument.h"
#import "MFPageCanvasView.h"
#import "MFPrintHTMLRenderer.h"
#import "MFMarkdownExporter.h"
#import "MFTemplateStore.h"
#import "MPDocument.h"
#import "MPDocumentTabbing.h"
#import <WebKit/WebKit.h>

@interface MFDocument () <MFPageCanvasViewDelegate, NSToolbarDelegate>
@property (nonatomic, strong) NSWindowController *mainWindowController;
@property (nonatomic, strong) NSScrollView *scrollView;
@property (nonatomic, strong) MFPageCanvasView *canvas;
@property (nonatomic, strong) NSTextField *inspectorLabel;
@property (nonatomic, strong) NSTextField *keyField;
@property (nonatomic, strong) NSButton *requiredButton;
@property (nonatomic, strong) NSButton *gridButton;
@property (nonatomic, strong) NSButton *fitButton;
@property (nonatomic, strong) NSButton *deleteButton;
@property (nonatomic, strong) NSButton *prevPageButton;
@property (nonatomic, strong) NSButton *nextPageButton;
@property (nonatomic, strong) NSButton *addPageButton;
@property (nonatomic, strong) NSTextField *pageLabel;
@property (nonatomic, strong) NSSlider *zoomSlider;
@property (nonatomic, strong) NSTextField *zoomLabel;
@property (nonatomic, strong) NSButton *zoomOutButton;
@property (nonatomic, strong) NSButton *zoomInButton;
@property (nonatomic, strong) NSButton *fitWidthButton;
@property (nonatomic, strong) NSButton *fitWindowCheckbox;
@property (nonatomic, strong) NSPopUpButton *modePopup;
@property (nonatomic, strong) NSStackView *swatchRow;
@property (nonatomic, strong) NSArray<NSColor *> *swatchColors;
@property (nonatomic, strong) WebView *printWebView; // offscreen for print
@end

static NSImage *MFSymbol(NSString *name)
{
    if (@available(macOS 11.0, *)) {
        NSImage *img = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
        if (img)
            return img;
    }
    NSImage *blank = [[NSImage alloc] initWithSize:NSMakeSize(18, 18)];
    return blank;
}

@implementation MFDocument

+ (BOOL)autosavesInPlace { return YES; }

+ (NSArray *)writableTypes
{
    return @[MFDocumentUTI];
}

+ (NSArray *)readableTypes
{
    return @[MFDocumentUTI];
}

- (NSString *)defaultDraftName
{
    return @"Untitled Form";
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _formModel = [MFDocumentModel blankLetterDocument];
        _editingMode = MFDocumentModeDesign;
    }
    return self;
}

- (void)makeWindowControllers
{
    NSRect screen = NSScreen.mainScreen.visibleFrame;
    CGFloat w = MIN(MAX(960, screen.size.width * 0.72), screen.size.width - 40);
    CGFloat h = MIN(MAX(740, screen.size.height * 0.85), screen.size.height - 40);
    NSWindow *window = [[NSWindow alloc]
        initWithContentRect:NSMakeRect(100, 100, w, h)
                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                             NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
                    backing:NSBackingStoreBuffered defer:NO];
    window.title = self.formModel.title ?: @"MyForms";
    window.tabbingMode = NSWindowTabbingModePreferred;
    window.tabbingIdentifier = MPDocumentTabbingIdentifier;
    window.frameAutosaveName = @"MyFormsDocument";

    NSView *content = window.contentView;

    NSToolbar *toolbar = [[NSToolbar alloc] initWithIdentifier:@"MyFormsToolbar"];
    toolbar.delegate = self;
    toolbar.displayMode = NSToolbarDisplayModeIconAndLabel;
    toolbar.allowsUserCustomization = NO;
    window.toolbar = toolbar;

    // Right inspector
    NSView *inspector = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 220, 100)];
    inspector.translatesAutoresizingMaskIntoConstraints = NO;
    inspector.wantsLayer = YES;
    inspector.layer.backgroundColor = NSColor.controlBackgroundColor.CGColor;

    self.modePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.modePopup addItemsWithTitles:@[@"Design", @"Fill"]];
    [self.modePopup selectItemAtIndex:self.editingMode];
    self.modePopup.target = self;
    self.modePopup.action = @selector(changeMode:);
    self.modePopup.translatesAutoresizingMaskIntoConstraints = NO;

    self.inspectorLabel = [NSTextField wrappingLabelWithString:@"Select a box, then type.\nBlue corner = resize."];
    self.inspectorLabel.translatesAutoresizingMaskIntoConstraints = NO;

    self.keyField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.keyField.placeholderString = @"Field key";
    self.keyField.translatesAutoresizingMaskIntoConstraints = NO;
    self.keyField.target = self;
    self.keyField.action = @selector(applyInspector:);

    self.requiredButton = [NSButton checkboxWithTitle:@"Required" target:self action:@selector(applyInspector:)];
    self.requiredButton.translatesAutoresizingMaskIntoConstraints = NO;

    self.gridButton = [NSButton checkboxWithTitle:@"Show grid" target:self action:@selector(toggleGrid:)];
    self.gridButton.state = NSControlStateValueOn;
    self.gridButton.translatesAutoresizingMaskIntoConstraints = NO;

    self.fitButton = [NSButton buttonWithTitle:@"Fit box to text" target:self action:@selector(fitSelected:)];
    self.fitButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.fitButton.bezelStyle = NSBezelStyleRounded;

    self.deleteButton = [NSButton buttonWithTitle:@"Delete box" target:self action:@selector(deleteSelected:)];
    self.deleteButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.deleteButton.bezelStyle = NSBezelStyleRounded;

    self.pageLabel = [NSTextField labelWithString:@"Page 1 of 1"];
    self.pageLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.prevPageButton = [NSButton buttonWithTitle:@"← Prev" target:self action:@selector(prevPage:)];
    self.nextPageButton = [NSButton buttonWithTitle:@"Next →" target:self action:@selector(nextPage:)];
    self.addPageButton = [NSButton buttonWithTitle:@"Add page" target:self action:@selector(addPage:)];
    for (NSButton *b in @[self.prevPageButton, self.nextPageButton, self.addPageButton]) {
        b.translatesAutoresizingMaskIntoConstraints = NO;
        b.bezelStyle = NSBezelStyleRounded;
    }
    NSStackView *pageRow = [NSStackView stackViewWithViews:@[self.prevPageButton, self.nextPageButton]];
    pageRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    pageRow.spacing = 6;
    pageRow.translatesAutoresizingMaskIntoConstraints = NO;

    self.zoomLabel = [NSTextField labelWithString:@"Zoom 100%"];
    self.zoomLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.zoomOutButton = [NSButton buttonWithTitle:@"−" target:self action:@selector(zoomOut:)];
    self.zoomOutButton.bezelStyle = NSBezelStyleRounded;
    self.zoomOutButton.toolTip = @"Zoom out (⌘−)";
    self.zoomOutButton.keyEquivalent = @"-";
    self.zoomOutButton.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    self.zoomInButton = [NSButton buttonWithTitle:@"+" target:self action:@selector(zoomIn:)];
    self.zoomInButton.bezelStyle = NSBezelStyleRounded;
    self.zoomInButton.toolTip = @"Zoom in (⌘+)";
    self.zoomInButton.keyEquivalent = @"="; // ⌘= / ⌘+
    self.zoomInButton.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    [self.zoomOutButton.widthAnchor constraintEqualToConstant:36].active = YES;
    [self.zoomInButton.widthAnchor constraintEqualToConstant:36].active = YES;
    self.zoomSlider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    self.zoomSlider.minValue = 0.35;
    self.zoomSlider.maxValue = 3.0;
    self.zoomSlider.doubleValue = 1.0;
    self.zoomSlider.translatesAutoresizingMaskIntoConstraints = NO;
    self.zoomSlider.target = self;
    self.zoomSlider.action = @selector(zoomChanged:);
    [self.zoomSlider.widthAnchor constraintEqualToConstant:140].active = YES;
    NSStackView *zoomRow = [NSStackView stackViewWithViews:@[ self.zoomOutButton, self.zoomSlider, self.zoomInButton ]];
    zoomRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    zoomRow.spacing = 6;
    zoomRow.translatesAutoresizingMaskIntoConstraints = NO;

    self.fitWidthButton = [NSButton buttonWithTitle:@"Fit page to window" target:self action:@selector(fitPageWidth:)];
    self.fitWidthButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.fitWidthButton.bezelStyle = NSBezelStyleRounded;
    self.fitWidthButton.toolTip = @"Zoom so the page fills the window width (⌘0)";
    self.fitWidthButton.keyEquivalent = @"0";
    self.fitWidthButton.keyEquivalentModifierMask = NSEventModifierFlagCommand;

    self.fitWindowCheckbox = [NSButton checkboxWithTitle:@"Zoom with window size"
                                                  target:self
                                                  action:@selector(toggleFitWindow:)];
    self.fitWindowCheckbox.translatesAutoresizingMaskIntoConstraints = NO;
    self.fitWindowCheckbox.state = NSControlStateValueOn; // widen window → bigger page
    self.fitWindowCheckbox.toolTip = @"When on, resizing the window zooms the page so text stays readable";

    // In-panel color swatches (no floating Colors window)
    NSArray<NSColor *> *swatches = @[
        NSColor.blackColor,
        NSColor.darkGrayColor,
        [NSColor colorWithSRGBRed:0.75 green:0.1 blue:0.1 alpha:1],
        [NSColor colorWithSRGBRed:0.1 green:0.35 blue:0.75 alpha:1],
        [NSColor colorWithSRGBRed:0.1 green:0.55 blue:0.25 alpha:1],
        [NSColor colorWithSRGBRed:0.85 green:0.45 blue:0.05 alpha:1],
        [NSColor colorWithSRGBRed:0.45 green:0.2 blue:0.65 alpha:1],
        NSColor.whiteColor,
    ];
    NSMutableArray *swatchButtons = [NSMutableArray array];
    for (NSColor *c in swatches) {
        NSImage *swatch = [NSImage imageWithSize:NSMakeSize(22, 22) flipped:NO drawingHandler:^BOOL(NSRect dst) {
            [c setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(dst, 1, 1) xRadius:3 yRadius:3] fill];
            [[NSColor separatorColor] setStroke];
            NSBezierPath *stroke = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(dst, 1, 1) xRadius:3 yRadius:3];
            stroke.lineWidth = 1;
            [stroke stroke];
            return YES;
        }];
        NSButton *b = [NSButton buttonWithImage:swatch target:self action:@selector(pickSwatch:)];
        b.bordered = NO;
        b.toolTip = @"Text color";
        b.tag = (NSInteger)swatchButtons.count;
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [b.widthAnchor constraintEqualToConstant:28].active = YES;
        [b.heightAnchor constraintEqualToConstant:28].active = YES;
        [swatchButtons addObject:b];
    }
    self.swatchColors = swatches;
    self.swatchRow = [NSStackView stackViewWithViews:swatchButtons];
    self.swatchRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    self.swatchRow.spacing = 6;
    self.swatchRow.translatesAutoresizingMaskIntoConstraints = NO;

    NSStackView *stack = [NSStackView stackViewWithViews:@[
        [NSTextField labelWithString:@"Mode"], self.modePopup,
        self.gridButton,
        [NSTextField labelWithString:@"Pages"],
        self.pageLabel, pageRow, self.addPageButton,
        [NSTextField labelWithString:@"Zoom (view only)"],
        self.zoomLabel, zoomRow, self.fitWidthButton, self.fitWindowCheckbox,
        self.inspectorLabel,
        self.keyField, self.requiredButton,
        [NSTextField labelWithString:@"Text color"],
        self.swatchRow,
        self.fitButton,
        self.deleteButton,
    ]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.spacing = 8;
    [inspector addSubview:stack];

    self.scrollView = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.scrollView.hasVerticalScroller = YES;
    self.scrollView.hasHorizontalScroller = YES;
    self.scrollView.borderType = NSNoBorder;
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.drawsBackground = YES;
    self.scrollView.backgroundColor = [NSColor colorWithWhite:0.92 alpha:1];

    self.canvas = [[MFPageCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 700, 900)];
    self.canvas.model = self.formModel;
    self.canvas.mode = self.editingMode;
    self.canvas.showsGrid = YES;
    self.canvas.delegate = self;
    self.scrollView.documentView = self.canvas;

    [content addSubview:self.scrollView];
    [content addSubview:inspector];

    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [self.scrollView.topAnchor constraintEqualToAnchor:content.topAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:content.bottomAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:inspector.leadingAnchor],
        [inspector.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [inspector.topAnchor constraintEqualToAnchor:content.topAnchor],
        [inspector.bottomAnchor constraintEqualToAnchor:content.bottomAnchor],
        [inspector.widthAnchor constraintEqualToConstant:230],
        [stack.leadingAnchor constraintEqualToAnchor:inspector.leadingAnchor constant:12],
        [stack.trailingAnchor constraintEqualToAnchor:inspector.trailingAnchor constant:-12],
        [stack.topAnchor constraintEqualToAnchor:inspector.topAnchor constant:12],
    ]];

    NSWindowController *wc = [[NSWindowController alloc] initWithWindow:window];
    [self addWindowController:wc];
    self.mainWindowController = wc;
    [self.canvas reloadFromModel];
    [self refreshPageLabel];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(scrollViewFrameChanged:)
                                                 name:NSViewFrameDidChangeNotification
                                               object:self.scrollView];
    self.scrollView.postsFrameChangedNotifications = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        MPAttachWindowToDocumentTabGroup(window);
        [window makeFirstResponder:self.canvas];
        [self fitPageWidth:nil]; // start readable in the window
    });
}

#pragma mark - Toolbar

- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar
{
    return [self toolbarDefaultItemIdentifiers:toolbar];
}

- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar
{
    return @[ @"AddText", @"AddField", @"AddShape", @"AddImage", @"DeleteBox",
              NSToolbarSpaceItemIdentifier,
              @"ZoomOut", @"ZoomIn", @"FitWidth",
              NSToolbarFlexibleSpaceItemIdentifier,
              @"OpenAsMD", @"ExportMD", @"PrintForm" ];
}

- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar
     itemForItemIdentifier:(NSToolbarItemIdentifier)itemIdentifier
 willBeInsertedIntoToolbar:(BOOL)flag
{
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:itemIdentifier];
    item.target = self;
    if ([itemIdentifier isEqualToString:@"AddText"]) {
        item.label = @"Text";
        item.toolTip = @"Add a text box";
        item.image = MFSymbol(@"text.alignleft");
        item.action = @selector(addTextBox:);
    } else if ([itemIdentifier isEqualToString:@"AddField"]) {
        item.label = @"Field";
        item.toolTip = @"Add a fillable field";
        item.image = MFSymbol(@"textbox");
        item.action = @selector(addField:);
    } else if ([itemIdentifier isEqualToString:@"AddShape"]) {
        item.label = @"Shape";
        item.toolTip = @"Add a rectangle";
        item.image = MFSymbol(@"rectangle");
        item.action = @selector(addShape:);
    } else if ([itemIdentifier isEqualToString:@"AddImage"]) {
        item.label = @"Image";
        item.toolTip = @"Add an image box";
        item.image = MFSymbol(@"photo");
        item.action = @selector(addImage:);
    } else if ([itemIdentifier isEqualToString:@"DeleteBox"]) {
        item.label = @"Delete";
        item.toolTip = @"Delete selected box (Delete key)";
        item.image = MFSymbol(@"trash");
        item.action = @selector(deleteSelected:);
    } else if ([itemIdentifier isEqualToString:@"ZoomOut"]) {
        item.label = @"Zoom −";
        item.toolTip = @"Zoom out (⌘−)";
        item.image = MFSymbol(@"minus.magnifyingglass");
        item.action = @selector(zoomOut:);
    } else if ([itemIdentifier isEqualToString:@"ZoomIn"]) {
        item.label = @"Zoom +";
        item.toolTip = @"Zoom in (⌘+)";
        item.image = MFSymbol(@"plus.magnifyingglass");
        item.action = @selector(zoomIn:);
    } else if ([itemIdentifier isEqualToString:@"FitWidth"]) {
        item.label = @"Fit";
        item.toolTip = @"Fit page to window width (⌘0). With “Zoom with window size”, dragging the window wider zooms in.";
        item.image = MFSymbol(@"arrow.up.left.and.arrow.down.right");
        item.action = @selector(fitPageWidth:);
    } else if ([itemIdentifier isEqualToString:@"OpenAsMD"]) {
        item.label = @"As Markdown";
        item.toolTip = @"Open this form as a classic editable Markdown document";
        item.image = MFSymbol(@"doc.plaintext");
        item.action = @selector(openAsMarkdownDocument:);
    } else if ([itemIdentifier isEqualToString:@"ExportMD"]) {
        item.label = @"Save .md";
        item.toolTip = @"Export Markdown to a file";
        item.image = MFSymbol(@"square.and.arrow.down");
        item.action = @selector(exportMarkdown:);
    } else if ([itemIdentifier isEqualToString:@"PrintForm"]) {
        item.label = @"Print";
        item.toolTip = @"Print or save PDF";
        item.image = MFSymbol(@"printer");
        item.action = @selector(printDocument:);
    }
    return item;
}

#pragma mark - Actions

- (void)setEditingMode:(MFDocumentMode)editingMode
{
    _editingMode = editingMode;
    self.formModel.preferredMode = editingMode;
    if (self.modePopup)
        [self.modePopup selectItemAtIndex:editingMode];
    if (self.canvas) {
        self.canvas.mode = editingMode;
        [self.canvas reloadFromModel];
    }
}

- (void)changeMode:(NSPopUpButton *)sender
{
    self.editingMode = (MFDocumentMode)sender.indexOfSelectedItem;
    [self updateChangeCount:NSChangeDone];
}

- (MFPage *)activePage
{
    NSInteger idx = self.canvas.pageIndex;
    if (idx < 0 || idx >= (NSInteger)self.formModel.pages.count)
        return self.formModel.pages.firstObject;
    return self.formModel.pages[idx];
}

- (void)refreshPageLabel
{
    NSInteger n = MAX((NSInteger)self.formModel.pages.count, 1);
    NSInteger i = MIN(MAX(self.canvas.pageIndex, 0), n - 1);
    self.canvas.pageIndex = i;
    self.pageLabel.stringValue = [NSString stringWithFormat:@"Page %ld of %ld", (long)(i + 1), (long)n];
    self.prevPageButton.enabled = (i > 0);
    self.nextPageButton.enabled = (i + 1 < n);
}

- (void)prevPage:(id)sender
{
    if (self.canvas.pageIndex <= 0) return;
    self.canvas.pageIndex -= 1;
    [self.canvas reloadFromModel];
    [self refreshPageLabel];
}

- (void)nextPage:(id)sender
{
    if (self.canvas.pageIndex + 1 >= (NSInteger)self.formModel.pages.count) return;
    self.canvas.pageIndex += 1;
    [self.canvas reloadFromModel];
    [self refreshPageLabel];
}

- (void)addPage:(id)sender
{
    if (self.editingMode != MFDocumentModeDesign) return;
    [self.formModel addPage];
    self.canvas.pageIndex = (NSInteger)self.formModel.pages.count - 1;
    [self.canvas reloadFromModel];
    [self refreshPageLabel];
    [self updateChangeCount:NSChangeDone];
}

- (void)deleteSelected:(id)sender
{
    if ([self.canvas deleteSelectedElement])
        [self updateChangeCount:NSChangeDone];
}

- (void)addTextBox:(id)sender
{
    if (self.editingMode != MFDocumentModeDesign) return;
    [self.formModel addTextBoxOnPage:self.activePage frame:NSMakeRect(72, 72, 240, 60)];
    [self.canvas reloadFromModel];
    [self refreshPageLabel];
    [self updateChangeCount:NSChangeDone];
}

- (void)addField:(id)sender
{
    if (self.editingMode != MFDocumentModeDesign) return;
    [self.formModel addFieldOnPage:self.activePage
                             frame:NSMakeRect(72, 160, 280, 32)
                               key:[NSString stringWithFormat:@"field_%ld", (long)self.formModel.allFields.count + 1]
                              type:MFFieldTypeText
                          required:YES];
    [self.canvas reloadFromModel];
    [self updateChangeCount:NSChangeDone];
}

- (void)addShape:(id)sender
{
    if (self.editingMode != MFDocumentModeDesign) return;
    [self.formModel addShapeOnPage:self.activePage frame:NSMakeRect(72, 220, 200, 80)];
    [self.canvas reloadFromModel];
    [self updateChangeCount:NSChangeDone];
}

- (void)addImage:(id)sender
{
    if (self.editingMode != MFDocumentModeDesign) return;
    [self.formModel addImageOnPage:self.activePage
                             frame:NSMakeRect(72, 320, 160, 120)
                      relativePath:@"media/placeholder.png"];
    [self.canvas reloadFromModel];
    [self updateChangeCount:NSChangeDone];
}

- (void)applyInspector:(id)sender
{
    MFElement *e = self.canvas.selectedElement;
    if (!e || e.kind != MFElementKindField) return;
    e.fieldKey = self.keyField.stringValue;
    e.fieldRequired = (self.requiredButton.state == NSControlStateValueOn);
    [self updateChangeCount:NSChangeDone];
}

- (void)pickSwatch:(NSButton *)sender
{
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.swatchColors.count)
        return;
    MFElement *e = self.canvas.selectedElement;
    if (!e) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Select a text box or field first";
        [alert runModal];
        return;
    }
    e.textColor = self.swatchColors[sender.tag];
    [self.canvas reloadFromModel];
    [self updateChangeCount:NSChangeDone];
}

- (void)toggleGrid:(NSButton *)sender
{
    self.canvas.showsGrid = (sender.state == NSControlStateValueOn);
}

- (void)fitSelected:(id)sender
{
    [self.canvas fitSelectedElementToContent];
    [self updateChangeCount:NSChangeDone];
}

- (void)refreshZoomLabel
{
    self.zoomLabel.stringValue =
        [NSString stringWithFormat:@"Zoom %.0f%%", self.canvas.zoomScale * 100.0];
    self.zoomSlider.doubleValue = self.canvas.zoomScale;
}

- (void)adjustZoomBy:(CGFloat)delta
{
    self.fitWindowCheckbox.state = NSControlStateValueOff;
    self.canvas.zoomScale = self.canvas.zoomScale + delta;
    [self refreshZoomLabel];
}

- (void)zoomIn:(id)sender
{
    [self adjustZoomBy:0.15];
}

- (void)zoomOut:(id)sender
{
    [self adjustZoomBy:-0.15];
}

- (void)zoomChanged:(NSSlider *)sender
{
    self.fitWindowCheckbox.state = NSControlStateValueOff;
    self.canvas.zoomScale = sender.doubleValue;
    [self refreshZoomLabel];
}

- (void)pageCanvasDidChangeZoom:(MFPageCanvasView *)canvas
{
    // Pinch / programmatic zoom — stop auto-fit so the user's level sticks.
    self.fitWindowCheckbox.state = NSControlStateValueOff;
    [self refreshZoomLabel];
}

- (void)fitPageWidth:(id)sender
{
    // Explicit Fit keeps following window size (what you want on a big display).
    if (sender != nil)
        self.fitWindowCheckbox.state = NSControlStateValueOn;
    CGFloat w = NSWidth(self.scrollView.contentView.bounds);
    if (w < 50)
        w = NSWidth(self.scrollView.bounds);
    [self.canvas fitZoomToWidth:w];
    [self refreshZoomLabel];
}

- (void)toggleFitWindow:(NSButton *)sender
{
    if (sender.state == NSControlStateValueOn)
        [self fitPageWidth:nil];
}

- (void)scrollViewFrameChanged:(NSNotification *)note
{
    if (self.fitWindowCheckbox.state == NSControlStateValueOn)
        [self fitPageWidth:nil];
}

+ (MFDocument *)openDocumentWithModel:(MFDocumentModel *)model
{
    MFDocument *doc = [[MFDocument alloc] init];
    doc.formModel = model;
    doc.editingMode = model.preferredMode;
    [[NSDocumentController sharedDocumentController] addDocument:doc];
    [doc makeWindowControllers];
    [doc showWindows];
    [doc updateChangeCount:NSChangeDone];
    return doc;
}

- (void)exportMarkdown:(id)sender
{
    NSString *md = [MFMarkdownExporter markdownFromModel:self.formModel];
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.allowedFileTypes = @[@"md"];
    panel.nameFieldStringValue =
        [NSString stringWithFormat:@"%@.md", self.formModel.title ?: @"form-export"];
    [panel beginSheetModalForWindow:self.mainWindowController.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        [md writeToURL:panel.URL atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    }];
}

- (void)viewMarkdown:(id)sender
{
    NSString *md = [MFMarkdownExporter markdownFromModel:self.formModel];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Markdown preview";
    alert.informativeText = md;
    [alert runModal];
}

- (IBAction)openAsMarkdownDocument:(id)sender
{
    NSString *md = [MFMarkdownExporter markdownFromModel:self.formModel];
    NSError *error = nil;
    MPDocument *doc = [[NSDocumentController sharedDocumentController]
        makeUntitledDocumentOfType:@"net.daringfireball.markdown" error:&error];
    if (!doc) {
        NSLog(@"Open as Markdown failed: %@", error);
        return;
    }
    [[NSDocumentController sharedDocumentController] addDocument:doc];
    [doc makeWindowControllers];
    doc.markdown = md; // after nib load so editor exists
    [doc showWindows];
}

#pragma mark - Canvas delegate

- (void)pageCanvasDidChangeModel:(MFPageCanvasView *)canvas
{
    [self refreshPageLabel];
    [self updateChangeCount:NSChangeDone];
}

- (void)pageCanvas:(MFPageCanvasView *)canvas didSelectElement:(MFElement *)element
{
    if (!element) {
        self.inspectorLabel.stringValue = @"Click a box to select.\nClick again (or Return) to type.\nDrag the edge to move · corner to resize.\nDelete key removes box.";
        return;
    }
    if (element.kind == MFElementKindField) {
        self.inspectorLabel.stringValue = [NSString stringWithFormat:@"Field (%@)",
                                           element.fieldType == MFFieldTypeDate ? @"date" :
                                           element.fieldType == MFFieldTypeCheckbox ? @"checkbox" :
                                           element.fieldType == MFFieldTypeSignature ? @"signature" : @"text"];
        self.keyField.stringValue = element.fieldKey ?: @"";
        self.requiredButton.state = element.fieldRequired ? NSControlStateValueOn : NSControlStateValueOff;
    } else {
        self.inspectorLabel.stringValue = MFElementKindField == element.kind ? @"Field" :
            (element.kind == MFElementKindShape ? @"Shape" :
             element.kind == MFElementKindImage ? @"Image" : @"Text box");
    }
}

#pragma mark - IO

- (BOOL)readFromURL:(NSURL *)url ofType:(NSString *)typeName error:(NSError **)outError
{
    // Package directory or file wrapper
    NSURL *package = url;
    if (![url.pathExtension isEqualToString:MFDocumentExtension] &&
        ![[NSFileManager.defaultManager contentsOfDirectoryAtPath:url.path error:NULL] containsObject:MFDocumentPackageFileName]) {
        // might be the package itself
    }
    MFDocumentModel *model = [MFDocumentModel modelWithContentsOfPackageURL:package error:outError];
    if (!model)
        return NO;
    self.formModel = model;
    self.editingMode = model.isTemplate ? MFDocumentModeFill : model.preferredMode;
    return YES;
}

- (BOOL)writeToURL:(NSURL *)url ofType:(NSString *)typeName error:(NSError **)outError
{
    if (self.formModel.isTemplate && self.editingMode == MFDocumentModeFill) {
        // Prefer save-as filled copy: clear template flag on the written file
        MFDocumentModel *copy = [self.formModel copy];
        copy.isTemplate = NO;
        copy.preferredMode = MFDocumentModeFill;
        BOOL ok = [copy writeToPackageURL:url error:outError];
        if (ok) {
            // Keep in-memory as non-template after save-as style write
            self.formModel.isTemplate = NO;
        }
        return ok;
    }
    self.formModel.preferredMode = self.editingMode;
    return [self.formModel writeToPackageURL:url error:outError];
}

- (BOOL)prepareSavePanel:(NSSavePanel *)savePanel
{
    savePanel.allowedFileTypes = @[MFDocumentExtension];
    if (self.formModel.isTemplate && self.editingMode == MFDocumentModeFill) {
        savePanel.nameFieldStringValue = @"Filled Contract";
        savePanel.message = @"Save a filled copy (template stays unchanged).";
    }
    return YES;
}

- (BOOL)saveToURL:(NSURL *)url ofType:(NSString *)typeName forSaveOperation:(NSSaveOperationType)saveOperation error:(NSError **)outError
{
    // When filling a template and user chooses Save, force Save As if URL is the template path
    if (self.formModel.isTemplate && self.editingMode == MFDocumentModeFill &&
        saveOperation == NSSaveOperation) {
        [self saveDocumentAs:nil];
        return YES;
    }
    return [super saveToURL:url ofType:typeName forSaveOperation:saveOperation error:outError];
}

#pragma mark - Print

- (void)printDocument:(id)sender
{
    NSArray *missing = self.formModel.missingRequiredFields;
    if (missing.count) {
        MFElement *first = missing.firstObject;
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Required fields are empty";
        alert.informativeText = [NSString stringWithFormat:
                                 @"Fill “%@” before printing.", first.fieldLabel.length ? first.fieldLabel : first.fieldKey];
        [alert addButtonWithTitle:@"OK"];
        [alert runModal];
        self.editingMode = MFDocumentModeFill;
        [self.modePopup selectItemAtIndex:MFDocumentModeFill];
        self.canvas.mode = MFDocumentModeFill;
        [self.canvas reloadFromModel];
        [self.canvas focusField:first];
        return;
    }

    NSString *html = [MFPrintHTMLRenderer HTMLStringForModel:self.formModel packageURL:self.fileURL];
    if (!self.printWebView)
        self.printWebView = [[WebView alloc] initWithFrame:NSMakeRect(0, 0, 612, 792)];
    [self.printWebView.mainFrame loadHTMLString:html baseURL:self.fileURL];

    // Give WebView a moment to layout, then print
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSPrintInfo *info = [NSPrintInfo sharedPrintInfo];
        info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0;
        NSPrintOperation *op = [self.printWebView.mainFrame.frameView printOperationWithPrintInfo:info];
        [op runOperationModalForWindow:self.mainWindowController.window
                              delegate:nil didRunSelector:NULL contextInfo:NULL];
    });
}

- (NSPrintOperation *)printOperationWithSettings:(NSDictionary *)printSettings error:(NSError **)outError
{
    // Routed through printDocument: for validation
    return nil;
}

@end
