#import "MFDocument.h"
#import "MFPageCanvasView.h"
#import "MFPrintHTMLRenderer.h"
#import "MFMarkdownExporter.h"
#import "MFTemplateStore.h"
#import "MPDocumentTabbing.h"
#import <WebKit/WebKit.h>

@interface MFDocument () <MFPageCanvasViewDelegate, NSToolbarDelegate>
@property (nonatomic, strong) NSWindowController *mainWindowController;
@property (nonatomic, strong) NSScrollView *scrollView;
@property (nonatomic, strong) MFPageCanvasView *canvas;
@property (nonatomic, strong) NSTextField *inspectorLabel;
@property (nonatomic, strong) NSTextField *keyField;
@property (nonatomic, strong) NSButton *requiredButton;
@property (nonatomic, strong) NSPopUpButton *modePopup;
@property (nonatomic, strong) NSColorWell *colorWell;
@property (nonatomic, strong) WebView *printWebView; // offscreen for print
@end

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
    NSWindow *window = [[NSWindow alloc]
        initWithContentRect:NSMakeRect(100, 100, 960, 740)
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
    window.toolbar = toolbar;

    // Right inspector
    NSView *inspector = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 220, 100)];
    inspector.translatesAutoresizingMaskIntoConstraints = NO;

    self.modePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.modePopup addItemsWithTitles:@[@"Design", @"Fill"]];
    [self.modePopup selectItemAtIndex:self.editingMode];
    self.modePopup.target = self;
    self.modePopup.action = @selector(changeMode:);
    self.modePopup.translatesAutoresizingMaskIntoConstraints = NO;

    self.inspectorLabel = [NSTextField wrappingLabelWithString:@"Select an element"];
    self.inspectorLabel.translatesAutoresizingMaskIntoConstraints = NO;

    self.keyField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.keyField.placeholderString = @"Field key";
    self.keyField.translatesAutoresizingMaskIntoConstraints = NO;
    self.keyField.target = self;
    self.keyField.action = @selector(applyInspector:);

    self.requiredButton = [NSButton checkboxWithTitle:@"Required" target:self action:@selector(applyInspector:)];
    self.requiredButton.translatesAutoresizingMaskIntoConstraints = NO;

    self.colorWell = [[NSColorWell alloc] initWithFrame:NSZeroRect];
    self.colorWell.translatesAutoresizingMaskIntoConstraints = NO;
    self.colorWell.target = self;
    self.colorWell.action = @selector(applyColor:);

    NSStackView *stack = [NSStackView stackViewWithViews:@[
        [NSTextField labelWithString:@"Mode"], self.modePopup,
        self.inspectorLabel, self.keyField, self.requiredButton,
        [NSTextField labelWithString:@"Text color"], self.colorWell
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

    self.canvas = [[MFPageCanvasView alloc] initWithFrame:NSMakeRect(0, 0, 700, 900)];
    self.canvas.model = self.formModel;
    self.canvas.mode = self.editingMode;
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
    dispatch_async(dispatch_get_main_queue(), ^{
        MPAttachWindowToDocumentTabGroup(window);
    });
}

#pragma mark - Toolbar

- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar
{
    return [self toolbarDefaultItemIdentifiers:toolbar];
}

- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar
{
    return @[ @"AddText", @"AddField", @"AddShape", @"AddImage", NSToolbarFlexibleSpaceItemIdentifier,
              @"ExportMD", @"PrintForm" ];
}

- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar
     itemForItemIdentifier:(NSToolbarItemIdentifier)itemIdentifier
 willBeInsertedIntoToolbar:(BOOL)flag
{
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:itemIdentifier];
    item.target = self;
    if ([itemIdentifier isEqualToString:@"AddText"]) {
        item.label = @"Text";
        item.action = @selector(addTextBox:);
    } else if ([itemIdentifier isEqualToString:@"AddField"]) {
        item.label = @"Field";
        item.action = @selector(addField:);
    } else if ([itemIdentifier isEqualToString:@"AddShape"]) {
        item.label = @"Shape";
        item.action = @selector(addShape:);
    } else if ([itemIdentifier isEqualToString:@"AddImage"]) {
        item.label = @"Image";
        item.action = @selector(addImage:);
    } else if ([itemIdentifier isEqualToString:@"ExportMD"]) {
        item.label = @"Markdown";
        item.action = @selector(exportMarkdown:);
    } else if ([itemIdentifier isEqualToString:@"PrintForm"]) {
        item.label = @"Print";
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
    return self.formModel.pages.firstObject;
}

- (void)addTextBox:(id)sender
{
    if (self.editingMode != MFDocumentModeDesign) return;
    [self.formModel addTextBoxOnPage:self.activePage frame:NSMakeRect(72, 72, 240, 60)];
    [self.canvas reloadFromModel];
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

- (void)applyColor:(NSColorWell *)sender
{
    MFElement *e = self.canvas.selectedElement;
    if (!e) return;
    e.textColor = sender.color;
    [self.canvas reloadFromModel];
    [self updateChangeCount:NSChangeDone];
}

- (void)exportMarkdown:(id)sender
{
    NSString *md = [MFMarkdownExporter markdownFromModel:self.formModel];
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.allowedFileTypes = @[@"md"];
    panel.nameFieldStringValue = @"form-export.md";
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

#pragma mark - Canvas delegate

- (void)pageCanvasDidChangeModel:(MFPageCanvasView *)canvas
{
    [self updateChangeCount:NSChangeDone];
}

- (void)pageCanvas:(MFPageCanvasView *)canvas didSelectElement:(MFElement *)element
{
    if (!element) {
        self.inspectorLabel.stringValue = @"Select an element";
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
    if (element.textColor)
        self.colorWell.color = element.textColor;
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
