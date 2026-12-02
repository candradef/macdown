#import "MFPageCanvasView.h"

static const CGFloat kMFHandle = 8;

@interface MFPageCanvasView ()
@property (nonatomic, strong) NSView *pageView;
- (void)pageCanvasSelectElement:(MFElement *)element;
@end

@interface MFElementView : NSView <NSTextFieldDelegate, NSTextViewDelegate>
@property (nonatomic, strong) MFElement *element;
@property (nonatomic) MFDocumentMode mode;
@property (nonatomic, weak) MFPageCanvasView *canvas;
@property (nonatomic, strong) NSTextField *labelField;
@property (nonatomic, strong) NSTextView *editor;
@property (nonatomic, strong) NSButton *checkbox;
@property (nonatomic) NSPoint dragStart;
@property (nonatomic) NSRect frameAtDragStart;
@property (nonatomic) BOOL resizing;
@end

@implementation MFElementView

- (instancetype)initWithElement:(MFElement *)element mode:(MFDocumentMode)mode canvas:(MFPageCanvasView *)canvas
{
    self = [super initWithFrame:element.frame];
    if (self) {
        _element = element;
        _mode = mode;
        _canvas = canvas;
        self.wantsLayer = YES;
        [self rebuildContent];
    }
    return self;
}

- (void)rebuildContent
{
    for (NSView *v in [self.subviews copy])
        [v removeFromSuperview];
    self.labelField = nil;
    self.editor = nil;
    self.checkbox = nil;

    MFElement *e = self.element;
    BOOL fillMode = (self.mode == MFDocumentModeFill);
    BOOL editableField = fillMode && e.kind == MFElementKindField;
    BOOL designEditText = (!fillMode && e.kind == MFElementKindTextBox);

    if (e.kind == MFElementKindShape) {
        self.layer.backgroundColor = e.fillColor.CGColor;
        self.layer.borderWidth = e.strokeWidth;
        self.layer.borderColor = e.strokeColor.CGColor;
        return;
    }

    if (e.kind == MFElementKindImage) {
        self.layer.backgroundColor = NSColor.controlBackgroundColor.CGColor;
        self.layer.borderWidth = 1;
        self.layer.borderColor = NSColor.separatorColor.CGColor;
        NSTextField *ph = [NSTextField labelWithString:e.imageRelativePath ?: @"Image"];
        ph.frame = NSInsetRect(self.bounds, 4, 4);
        ph.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [self addSubview:ph];
        return;
    }

    if (e.kind == MFElementKindField && e.fieldType == MFFieldTypeCheckbox) {
        self.layer.backgroundColor = e.fillColor.CGColor;
        NSButton *cb = [NSButton checkboxWithTitle:e.fieldLabel ?: @"" target:self action:@selector(toggleCheckbox:)];
        cb.state = ([e.text isEqualToString:@"1"]) ? NSControlStateValueOn : NSControlStateValueOff;
        cb.enabled = editableField || !fillMode;
        cb.frame = NSInsetRect(self.bounds, 2, 2);
        cb.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        self.checkbox = cb;
        [self addSubview:cb];
        return;
    }

    self.layer.backgroundColor = (e.kind == MFElementKindField ? e.fillColor.CGColor : NSColor.clearColor.CGColor);
    if (e.kind == MFElementKindField) {
        self.layer.borderWidth = MAX(e.strokeWidth, 1);
        self.layer.borderColor = e.strokeColor.CGColor;
    }

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSInsetRect(self.bounds, 2, 2)];
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scroll.hasVerticalScroller = (e.fieldType == MFFieldTypeMultiline || e.kind == MFElementKindTextBox);
    scroll.borderType = NSNoBorder;
    scroll.drawsBackground = NO;

    NSTextView *tv = [[NSTextView alloc] initWithFrame:scroll.contentView.bounds];
    tv.string = e.text ?: @"";
    tv.font = [NSFont fontWithName:e.fontName size:e.fontSize] ?: [NSFont systemFontOfSize:e.fontSize];
    tv.textColor = e.textColor;
    tv.delegate = self;
    tv.editable = editableField || designEditText;
    tv.selectable = YES;
    tv.drawsBackground = NO;
    tv.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    if (e.kind == MFElementKindField && e.text.length == 0 && e.fieldLabel.length)
        tv.string = @""; // placeholder via tool tip
    self.toolTip = e.fieldLabel.length ? e.fieldLabel : e.fieldKey;
    self.editor = tv;
    scroll.documentView = tv;
    [self addSubview:scroll];
}

- (void)toggleCheckbox:(NSButton *)sender
{
    self.element.text = (sender.state == NSControlStateValueOn) ? @"1" : @"0";
    [self.canvas.delegate pageCanvasDidChangeModel:self.canvas];
}

- (void)textDidChange:(NSNotification *)notification
{
    self.element.text = self.editor.string ?: @"";
    [self.canvas.delegate pageCanvasDidChangeModel:self.canvas];
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (void)mouseDown:(NSEvent *)event
{
    [self.canvas pageCanvasSelectElement:self.element];
    if (self.mode == MFDocumentModeFill) {
        if (self.element.kind == MFElementKindField)
            [self.window makeFirstResponder:self.editor ?: self.checkbox];
        return;
    }
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    NSRect handle = NSMakeRect(NSWidth(self.bounds) - kMFHandle, 0, kMFHandle, kMFHandle);
    self.resizing = NSPointInRect(p, handle);
    self.dragStart = event.locationInWindow;
    self.frameAtDragStart = self.frame;
}

- (void)mouseDragged:(NSEvent *)event
{
    if (self.mode == MFDocumentModeFill)
        return;
    NSPoint cur = event.locationInWindow;
    CGFloat dx = cur.x - self.dragStart.x;
    CGFloat dy = cur.y - self.dragStart.y;
    // Cocoa window coords: y up; our model y down from page top — canvas flips
    if (self.resizing) {
        NSRect f = self.frameAtDragStart;
        f.size.width = MAX(24, f.size.width + dx);
        f.size.height = MAX(20, f.size.height - dy);
        self.frame = f;
    } else {
        NSRect f = self.frameAtDragStart;
        f.origin.x += dx;
        f.origin.y += dy;
        self.frame = f;
    }
    [self syncFrameToElement];
}

- (void)mouseUp:(NSEvent *)event
{
    if (self.mode == MFDocumentModeDesign) {
        [self syncFrameToElement];
        [self.canvas.delegate pageCanvasDidChangeModel:self.canvas];
    }
}

- (void)syncFrameToElement
{
    // Convert view frame (bottom-left in canvas) to model (top-left page coords)
    NSView *page = self.superview;
    CGFloat pageH = page.bounds.size.height;
    NSRect vf = self.frame;
    self.element.frame = NSMakeRect(vf.origin.x,
                                    pageH - vf.origin.y - vf.size.height,
                                    vf.size.width, vf.size.height);
}

- (void)drawRect:(NSRect)dirtyRect
{
    [super drawRect:dirtyRect];
    if (self.canvas.selectedElement == self.element && self.mode == MFDocumentModeDesign) {
        [[NSColor systemBlueColor] setStroke];
        NSFrameRect(self.bounds);
        NSRect handle = NSMakeRect(NSWidth(self.bounds) - kMFHandle, 0, kMFHandle, kMFHandle);
        [[NSColor systemBlueColor] setFill];
        NSRectFill(handle);
    }
}

@end

@implementation MFPageCanvasView

- (instancetype)initWithFrame:(NSRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        self.layer.backgroundColor = NSColor.windowBackgroundColor.CGColor;
    }
    return self;
}

- (MFPage *)currentPage
{
    if (self.pageIndex < 0 || self.pageIndex >= (NSInteger)self.model.pages.count)
        return nil;
    return self.model.pages[self.pageIndex];
}

- (void)reloadFromModel
{
    [self.pageView removeFromSuperview];
    MFPage *page = self.currentPage;
    if (!page)
        return;

    CGFloat scale = 1.0;
    NSSize size = page.size;
    NSView *pageView = [[NSView alloc] initWithFrame:NSMakeRect(40, 40, size.width * scale, size.height * scale)];
    pageView.wantsLayer = YES;
    pageView.layer.backgroundColor = NSColor.whiteColor.CGColor;
    pageView.layer.borderWidth = 1;
    pageView.layer.borderColor = NSColor.separatorColor.CGColor;
    pageView.shadow = [[NSShadow alloc] init];
    pageView.shadow.shadowBlurRadius = 8;
    pageView.shadow.shadowColor = [NSColor colorWithWhite:0 alpha:0.2];

    CGFloat pageH = size.height;
    for (MFElement *e in page.elementsSortedByZIndex) {
        NSRect modelFrame = e.frame;
        NSRect viewFrame = NSMakeRect(modelFrame.origin.x,
                                      pageH - modelFrame.origin.y - modelFrame.size.height,
                                      modelFrame.size.width, modelFrame.size.height);
        MFElementView *ev = [[MFElementView alloc] initWithElement:e mode:self.mode canvas:self];
        ev.frame = viewFrame;
        [pageView addSubview:ev];
    }
    self.pageView = pageView;
    [self addSubview:pageView];
    self.frame = NSMakeRect(0, 0, size.width + 80, size.height + 80);
}

- (void)pageCanvasSelectElement:(MFElement *)element
{
    self.selectedElement = element;
    for (NSView *v in self.pageView.subviews)
        [v setNeedsDisplay:YES];
    [self.delegate pageCanvas:self didSelectElement:element];
}

- (void)setSelectedElement:(MFElement *)selectedElement
{
    _selectedElement = selectedElement;
    [self setNeedsDisplay:YES];
}

- (void)focusField:(MFElement *)field
{
    [self pageCanvasSelectElement:field];
    for (NSView *v in self.pageView.subviews) {
        if (![v isKindOfClass:[MFElementView class]])
            continue;
        MFElementView *ev = (MFElementView *)v;
        if (ev.element == field) {
            [self.window makeFirstResponder:ev.editor ?: ev.checkbox ?: ev];
            break;
        }
    }
}

- (void)mouseDown:(NSEvent *)event
{
    if (self.mode == MFDocumentModeDesign)
        [self pageCanvasSelectElement:nil];
}

@end
