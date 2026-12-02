#import "MFPageCanvasView.h"

static const CGFloat kMFHandle = 14;

@interface MFPageBackgroundView : NSView
@property (nonatomic) BOOL showsGrid;
@property (nonatomic) CGFloat gridStep;   // view points (scales with zoom)
@property (nonatomic) CGFloat marginInset; // view points
@end

@implementation MFPageBackgroundView
- (void)drawRect:(NSRect)dirtyRect
{
    [[NSColor whiteColor] setFill];
    NSRectFill(self.bounds);
    if (!self.showsGrid)
        return;
    NSBezierPath *path = [NSBezierPath bezierPath];
    path.lineWidth = 1;
    [[NSColor colorWithWhite:0.88 alpha:1] setStroke];
    CGFloat step = self.gridStep > 1 ? self.gridStep : 36;
    for (CGFloat x = step; x < NSWidth(self.bounds); x += step) {
        [path moveToPoint:NSMakePoint(x, 0)];
        [path lineToPoint:NSMakePoint(x, NSHeight(self.bounds))];
    }
    for (CGFloat y = step; y < NSHeight(self.bounds); y += step) {
        [path moveToPoint:NSMakePoint(0, y)];
        [path lineToPoint:NSMakePoint(NSWidth(self.bounds), y)];
    }
    [path stroke];
    CGFloat inset = self.marginInset > 1 ? self.marginInset : 72;
    [[NSColor colorWithCalibratedRed:0.75 green:0.85 blue:1 alpha:1] setStroke];
    NSBezierPath *margin = [NSBezierPath bezierPathWithRect:NSInsetRect(self.bounds, inset, inset)];
    margin.lineWidth = 1;
    CGFloat dash[2] = {4, 4};
    [margin setLineDash:dash count:2 phase:0];
    [margin stroke];
}
@end

@interface MFPageCanvasView ()
@property (nonatomic, strong) MFPageBackgroundView *pageView;
- (void)pageCanvasSelectElement:(MFElement *)element;
@end

@interface MFElementView : NSView <NSTextViewDelegate>
@property (nonatomic, strong) MFElement *element;
@property (nonatomic) MFDocumentMode mode;
@property (nonatomic, weak) MFPageCanvasView *canvas;
@property (nonatomic, strong) NSTextView *editor;
@property (nonatomic, strong) NSButton *checkbox;
@property (nonatomic, weak) NSScrollView *textScroll;
@property (nonatomic) NSPoint dragStart;
@property (nonatomic) NSRect frameAtDragStart;
@property (nonatomic) BOOL resizing;
@property (nonatomic) BOOL geometryUndoPrepared;
- (void)growToFitTextAnimated:(BOOL)animated;
- (void)beginEditingText;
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
    self.editor = nil;
    self.checkbox = nil;
    self.textScroll = nil;

    MFElement *e = self.element;
    BOOL fillMode = (self.mode == MFDocumentModeFill);
    BOOL editableField = fillMode && e.kind == MFElementKindField;
    BOOL designEditText = (!fillMode && (e.kind == MFElementKindTextBox || e.kind == MFElementKindField));

    if (e.kind == MFElementKindShape) {
        self.layer.backgroundColor = e.fillColor.CGColor;
        self.layer.borderWidth = MAX(e.strokeWidth, 1);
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

    if (e.kind == MFElementKindField) {
        self.layer.backgroundColor = e.fillColor.CGColor;
        self.layer.borderWidth = MAX(e.strokeWidth, 1);
        self.layer.borderColor = e.strokeColor.CGColor;
    } else {
        self.layer.backgroundColor = [[NSColor whiteColor] colorWithAlphaComponent:0.01].CGColor;
        self.layer.borderWidth = 0;
    }

    // Leave a strip at the bottom-right free of the editor so resize handle stays hittable.
    NSRect textFrame = NSInsetRect(self.bounds, 3, 3);
    if (self.mode == MFDocumentModeDesign)
        textFrame.size.height = MAX(16, textFrame.size.height - (kMFHandle - 2));

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:textFrame];
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scroll.hasVerticalScroller = NO;
    scroll.hasHorizontalScroller = NO;
    scroll.borderType = NSNoBorder;
    scroll.drawsBackground = NO;
    scroll.autohidesScrollers = YES;

    NSTextView *tv = [[NSTextView alloc] initWithFrame:scroll.contentView.bounds];
    tv.minSize = NSMakeSize(0, 0);
    tv.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    tv.verticallyResizable = YES;
    tv.horizontallyResizable = NO;
    tv.autoresizingMask = NSViewWidthSizable;
    tv.textContainer.widthTracksTextView = YES;
    tv.textContainer.containerSize = NSMakeSize(textFrame.size.width, CGFLOAT_MAX);
    tv.string = e.text ?: @"";
    // Font is scaled by canvas zoom so NSTextView stays editable (no frame/bounds scale hack).
    CGFloat z = MAX(self.canvas.zoomScale, 0.35);
    CGFloat displaySize = e.fontSize * z;
    tv.font = [NSFont fontWithName:e.fontName size:displaySize] ?: [NSFont systemFontOfSize:displaySize];
    tv.textColor = e.textColor ?: NSColor.textColor;
    tv.delegate = self;
    tv.editable = editableField || designEditText;
    tv.selectable = YES;
    tv.allowsUndo = YES; // ⌘Z while typing in a box
    tv.drawsBackground = NO;
    tv.richText = NO;
    tv.importsGraphics = NO;
    self.toolTip = e.fieldLabel.length ? e.fieldLabel : (e.fieldKey.length ? e.fieldKey : @"Click to edit · drag border to move · corner to resize");
    self.editor = tv;
    self.textScroll = scroll;
    scroll.documentView = tv;
    [self addSubview:scroll];
}

- (void)toggleCheckbox:(NSButton *)sender
{
    if ([self.canvas.delegate respondsToSelector:@selector(pageCanvas:prepareUndoWithActionName:)])
        [self.canvas.delegate pageCanvas:self.canvas prepareUndoWithActionName:@"Checkbox"];
    self.element.text = (sender.state == NSControlStateValueOn) ? @"1" : @"0";
    [self.canvas.delegate pageCanvasDidChangeModel:self.canvas];
}

- (void)textDidChange:(NSNotification *)notification
{
    self.element.text = self.editor.string ?: @"";
    if (self.mode == MFDocumentModeDesign)
        [self growToFitTextAnimated:NO];
    [self.canvas.delegate pageCanvasDidChangeModel:self.canvas];
}

- (void)growToFitTextAnimated:(BOOL)animated
{
    if (!self.editor)
        return;
    [self.editor.layoutManager ensureLayoutForTextContainer:self.editor.textContainer];
    NSRect used = [self.editor.layoutManager usedRectForTextContainer:self.editor.textContainer];
    CGFloat z = MAX(self.canvas.zoomScale, 0.35);
    CGFloat needed = ceil(used.size.height) + 10 * z + (self.mode == MFDocumentModeDesign ? kMFHandle : 4);
    needed = MAX(needed, self.element.fontSize * z + 16 * z);
    // Don't grow past remaining page height
    NSView *page = self.superview;
    CGFloat maxH = NSMaxY(page.bounds) - self.frame.origin.y - 8;
    needed = MIN(needed, MAX(40 * z, maxH));

    if (fabs(needed - self.frame.size.height) < 1)
        return;

    NSRect f = self.frame;
    // Keep top edge fixed in page/model space (view y grows downward when height increases from bottom-left origin)
    CGFloat top = f.origin.y + f.size.height;
    f.size.height = needed;
    f.origin.y = top - needed;
    self.frame = f;
    [self syncFrameToElement];
    [self setNeedsDisplay:YES];
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (NSRect)resizeHandleRect
{
    return NSMakeRect(NSWidth(self.bounds) - kMFHandle, 0, kMFHandle, kMFHandle);
}

/** Thin edge used to move a selected box without entering text edit. */
- (BOOL)pointInMoveChrome:(NSPoint)local
{
    const CGFloat edge = 8;
    NSRect b = self.bounds;
    if (local.x <= NSMinX(b) + edge) return YES;
    if (local.x >= NSMaxX(b) - edge && !NSPointInRect(local, [self resizeHandleRect])) return YES;
    if (local.y >= NSMaxY(b) - edge) return YES; // top strip
    if (local.y <= NSMinY(b) + 3) return YES;    // bottom hairline
    return NO;
}

- (BOOL)isEditingText
{
    return self.editor && self.window.firstResponder == self.editor;
}

- (NSView *)hitTest:(NSPoint)point
{
    // point is in superview coordinates.
    NSPoint local = [self convertPoint:point fromView:self.superview];
    if (self.mode == MFDocumentModeDesign && NSPointInRect(local, self.bounds)) {
        if (NSPointInRect(local, [self resizeHandleRect]))
            return self;
        BOOL selected = (self.canvas.selectedElement == self.element);
        BOOL editing = [self isEditingText];
        // Selected / editing: clicks in the text area go to the text view so you can type.
        // Edge chrome still hits this view so you can drag to move.
        if ((selected || editing) && self.editor.isEditable && self.textScroll
            && NSPointInRect(local, self.textScroll.frame)
            && ![self pointInMoveChrome:local])
            return [super hitTest:point];
        return self;
    }
    return [super hitTest:point];
}

- (void)beginEditingText
{
    if (!self.editor.isEditable)
        return;
    [self.canvas pageCanvasSelectElement:self.element];
    [self.window makeFirstResponder:self.editor];
}

- (void)mouseDown:(NSEvent *)event
{
    BOOL alreadySelected = (self.canvas.selectedElement == self.element);
    [self.canvas pageCanvasSelectElement:self.element];
    if (self.mode == MFDocumentModeFill) {
        if (self.element.kind == MFElementKindField)
            [self.window makeFirstResponder:self.editor ?: self.checkbox];
        return;
    }
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    self.resizing = NSPointInRect(p, [self resizeHandleRect]);
    BOOL wantsEdit = self.editor.isEditable && !self.resizing
        && (event.clickCount >= 2 || (alreadySelected && ![self pointInMoveChrome:p]));
    if (wantsEdit) {
        [self beginEditingText];
        return;
    }
    if (!self.resizing && [self isEditingText] && [self pointInMoveChrome:p])
        [self.window makeFirstResponder:self]; // leave edit so edge-drag can move
    self.dragStart = event.locationInWindow;
    self.frameAtDragStart = self.frame;
    self.geometryUndoPrepared = NO;
}

- (void)mouseDragged:(NSEvent *)event
{
    if (self.mode == MFDocumentModeFill)
        return;
    if (!self.geometryUndoPrepared) {
        self.geometryUndoPrepared = YES;
        NSString *name = self.resizing ? @"Resize" : @"Move";
        if ([self.canvas.delegate respondsToSelector:@selector(pageCanvas:prepareUndoWithActionName:)])
            [self.canvas.delegate pageCanvas:self.canvas prepareUndoWithActionName:name];
    }
    NSPoint cur = event.locationInWindow;
    CGFloat dx = cur.x - self.dragStart.x;
    CGFloat dy = cur.y - self.dragStart.y;
    if (self.resizing) {
        NSRect f = self.frameAtDragStart;
        f.size.width = MAX(48, f.size.width + dx);
        f.size.height = MAX(28, f.size.height - dy);
        CGFloat top = self.frameAtDragStart.origin.y + self.frameAtDragStart.size.height;
        f.origin.y = top - f.size.height;
        self.frame = f;
    } else {
        NSRect f = self.frameAtDragStart;
        f.origin.x += dx;
        f.origin.y += dy;
        self.frame = f;
    }
    [self syncFrameToElement];
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event
{
    if (self.mode == MFDocumentModeDesign && self.geometryUndoPrepared) {
        [self syncFrameToElement];
        [self.canvas.delegate pageCanvasDidChangeModel:self.canvas];
    }
    self.geometryUndoPrepared = NO;
}

- (void)syncFrameToElement
{
    NSView *page = self.superview;
    CGFloat z = MAX(self.canvas.zoomScale, 0.35);
    // View is laid out in zoomed coordinates; model stays Letter points.
    CGFloat pageH = page.bounds.size.height / z;
    NSRect vf = self.frame;
    self.element.frame = NSMakeRect(vf.origin.x / z,
                                    pageH - (vf.origin.y / z) - (vf.size.height / z),
                                    vf.size.width / z, vf.size.height / z);
}

- (void)drawRect:(NSRect)dirtyRect
{
    [super drawRect:dirtyRect];
    if (self.mode != MFDocumentModeDesign)
        return;
    BOOL selected = (self.canvas.selectedElement == self.element);
    if (selected) {
        [[NSColor systemBlueColor] setStroke];
        NSBezierPath *border = [NSBezierPath bezierPathWithRect:NSInsetRect(self.bounds, 0.5, 0.5)];
        border.lineWidth = 2;
        [border stroke];
        NSRect handle = [self resizeHandleRect];
        [[NSColor systemBlueColor] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:handle xRadius:2 yRadius:2] fill];
        // Corner grip lines
        [[NSColor whiteColor] setStroke];
        NSBezierPath *grip = [NSBezierPath bezierPath];
        grip.lineWidth = 1.5;
        [grip moveToPoint:NSMakePoint(NSMinX(handle) + 3, NSMinY(handle) + 3)];
        [grip lineToPoint:NSMakePoint(NSMaxX(handle) - 3, NSMaxY(handle) - 3)];
        [grip moveToPoint:NSMakePoint(NSMinX(handle) + 7, NSMinY(handle) + 3)];
        [grip lineToPoint:NSMakePoint(NSMaxX(handle) - 3, NSMaxY(handle) - 7)];
        [grip stroke];
    } else if (self.element.kind == MFElementKindTextBox) {
        [[NSColor colorWithWhite:0.85 alpha:1] setStroke];
        NSFrameRect(self.bounds);
    }
}

@end

@implementation MFPageCanvasView

- (instancetype)initWithFrame:(NSRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self) {
        _showsGrid = YES;
        _zoomScale = 1.0;
        self.wantsLayer = YES;
        self.layer.backgroundColor = NSColor.windowBackgroundColor.CGColor;
    }
    return self;
}

- (void)setZoomScale:(CGFloat)zoomScale
{
    CGFloat z = MAX(0.35, MIN(zoomScale, 3.0));
    if (fabs(z - _zoomScale) < 0.001)
        return;
    _zoomScale = z;
    [self reloadFromModel];
}

- (void)magnifyWithEvent:(NSEvent *)event
{
    // Trackpad pinch → zoom the Letter page (print size unchanged).
    CGFloat next = self.zoomScale * (1.0 + event.magnification);
    self.zoomScale = next;
    if ([self.delegate respondsToSelector:@selector(pageCanvasDidChangeZoom:)])
        [self.delegate pageCanvasDidChangeZoom:self];
}

- (void)fitZoomToWidth:(CGFloat)width
{
    MFPage *page = self.currentPage;
    if (!page || page.size.width < 1)
        return;
    // padding around page (40 each side in layout)
    CGFloat available = MAX(200, width - 80);
    self.zoomScale = available / page.size.width;
}

- (MFPage *)currentPage
{
    if (self.pageIndex < 0 || self.pageIndex >= (NSInteger)self.model.pages.count)
        return nil;
    return self.model.pages[self.pageIndex];
}

- (void)reloadFromModel
{
    NSString *selectedId = self.selectedElement.elementId;
    [self.pageView removeFromSuperview];
    MFPage *page = self.currentPage;
    if (!page)
        return;

    NSSize size = page.size;
    CGFloat zoom = (self.zoomScale > 0.01) ? self.zoomScale : 1.0;
    // Lay out in zoomed view points (identity bounds). Scaling via bounds≠frame breaks NSTextView editing.
    NSSize viewSize = NSMakeSize(size.width * zoom, size.height * zoom);
    MFPageBackgroundView *pageView =
        [[MFPageBackgroundView alloc] initWithFrame:NSMakeRect(40, 40, viewSize.width, viewSize.height)];
    pageView.showsGrid = self.showsGrid && self.mode == MFDocumentModeDesign;
    pageView.gridStep = 36.0 * zoom;
    pageView.marginInset = 72.0 * zoom;
    pageView.wantsLayer = YES;
    pageView.shadow = [[NSShadow alloc] init];
    pageView.shadow.shadowBlurRadius = 8;
    pageView.shadow.shadowColor = [NSColor colorWithWhite:0 alpha:0.18];
    pageView.layer.borderWidth = 1;
    pageView.layer.borderColor = NSColor.separatorColor.CGColor;

    CGFloat pageH = size.height;
    MFElement *reselect = nil;
    for (MFElement *e in page.elementsSortedByZIndex) {
        NSRect modelFrame = e.frame;
        NSRect viewFrame = NSMakeRect(modelFrame.origin.x * zoom,
                                      (pageH - modelFrame.origin.y - modelFrame.size.height) * zoom,
                                      modelFrame.size.width * zoom,
                                      modelFrame.size.height * zoom);
        MFElementView *ev = [[MFElementView alloc] initWithElement:e mode:self.mode canvas:self];
        ev.frame = viewFrame;
        [pageView addSubview:ev];
        if (selectedId.length && [e.elementId isEqualToString:selectedId])
            reselect = e;
    }
    self.pageView = pageView;
    [self addSubview:pageView];
    self.frame = NSMakeRect(0, 0, size.width * zoom + 80, size.height * zoom + 80);
    if (reselect)
        [self pageCanvasSelectElement:reselect];
}

- (void)setShowsGrid:(BOOL)showsGrid
{
    _showsGrid = showsGrid;
    self.pageView.showsGrid = showsGrid && self.mode == MFDocumentModeDesign;
    [self.pageView setNeedsDisplay:YES];
}

- (void)pageCanvasSelectElement:(MFElement *)element
{
    self.selectedElement = element;
    for (NSView *v in self.pageView.subviews)
        [v setNeedsDisplay:YES];
    [self.delegate pageCanvas:self didSelectElement:element];
}

- (void)applySelectedTextColor:(NSColor *)color
{
    if (!self.selectedElement || !color)
        return;
    self.selectedElement.textColor = color;
    for (NSView *v in self.pageView.subviews) {
        if (![v isKindOfClass:[MFElementView class]])
            continue;
        MFElementView *ev = (MFElementView *)v;
        if (ev.element == self.selectedElement && ev.editor)
            ev.editor.textColor = color;
    }
}

- (void)fitSelectedElementToContent
{
    if (!self.selectedElement)
        return;
    for (NSView *v in self.pageView.subviews) {
        if (![v isKindOfClass:[MFElementView class]])
            continue;
        MFElementView *ev = (MFElementView *)v;
        if (ev.element == self.selectedElement) {
            if ([self.delegate respondsToSelector:@selector(pageCanvas:prepareUndoWithActionName:)])
                [self.delegate pageCanvas:self prepareUndoWithActionName:@"Fit to Text"];
            [ev growToFitTextAnimated:YES];
            [self.delegate pageCanvasDidChangeModel:self];
            break;
        }
    }
}

- (BOOL)deleteSelectedElement
{
    if (!self.selectedElement || self.mode != MFDocumentModeDesign)
        return NO;
    // Don't delete while actively typing in a field/box
    for (NSView *v in self.pageView.subviews) {
        if (![v isKindOfClass:[MFElementView class]])
            continue;
        MFElementView *ev = (MFElementView *)v;
        if (ev.element == self.selectedElement && self.window.firstResponder == ev.editor)
            return NO;
    }
    MFElement *el = self.selectedElement;
    if ([self.delegate respondsToSelector:@selector(pageCanvas:prepareUndoWithActionName:)])
        [self.delegate pageCanvas:self prepareUndoWithActionName:@"Delete"];
    if (![self.model removeElement:el])
        return NO;
    self.selectedElement = nil;
    [self reloadFromModel];
    [self.delegate pageCanvasDidChangeModel:self];
    [self.delegate pageCanvas:self didSelectElement:nil];
    return YES;
}

- (BOOL)acceptsFirstResponder { return YES; }

- (void)keyDown:(NSEvent *)event
{
    // 51 = Delete (backspace), 117 = Forward Delete
    if ((event.keyCode == 51 || event.keyCode == 117) && [self deleteSelectedElement])
        return;
    // Return / Enter on a selected text/field box starts editing.
    NSString *chars = event.charactersIgnoringModifiers ?: @"";
    if (([chars isEqualToString:@"\r"] || [chars isEqualToString:@"\n"]) && self.selectedElement) {
        for (NSView *v in self.pageView.subviews) {
            if (![v isKindOfClass:[MFElementView class]])
                continue;
            MFElementView *ev = (MFElementView *)v;
            if (ev.element == self.selectedElement && ev.editor.isEditable) {
                [ev beginEditingText];
                return;
            }
        }
    }
    [super keyDown:event];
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
