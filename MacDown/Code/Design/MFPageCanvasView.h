#import <Cocoa/Cocoa.h>
#import "MFDocumentModel.h"

@class MFPageCanvasView;

@protocol MFPageCanvasViewDelegate <NSObject>
- (void)pageCanvasDidChangeModel:(MFPageCanvasView *)canvas;
- (void)pageCanvas:(MFPageCanvasView *)canvas didSelectElement:(MFElement *)element;
@optional
- (void)pageCanvasDidChangeZoom:(MFPageCanvasView *)canvas;
/** Register an undo snapshot of the current model before a geometry/delete change. */
- (void)pageCanvas:(MFPageCanvasView *)canvas prepareUndoWithActionName:(NSString *)name;
@end

@interface MFPageCanvasView : NSView
@property (nonatomic, strong) MFDocumentModel *model;
@property (nonatomic) NSInteger pageIndex;
@property (nonatomic) MFDocumentMode mode;
@property (nonatomic) BOOL showsGrid; // Design aid; default YES
/** Visual zoom of the page (1.0 = 100%). Does not change print page size. */
@property (nonatomic) CGFloat zoomScale;
@property (nonatomic, weak) id<MFPageCanvasViewDelegate> delegate;
@property (nonatomic, weak) MFElement *selectedElement;
- (void)reloadFromModel;
/** Update the on-canvas text color for the selected element without rebuilding the page. */
- (void)applySelectedTextColor:(NSColor *)color;
- (void)focusField:(MFElement *)field;
/** Enlarge selected text/field box to fit its content. */
- (void)fitSelectedElementToContent;
- (BOOL)deleteSelectedElement;
/** Set zoom so page width fills `width` (minus padding). */
- (void)fitZoomToWidth:(CGFloat)width;
@end
