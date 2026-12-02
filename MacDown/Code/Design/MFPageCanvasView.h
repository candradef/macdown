#import <Cocoa/Cocoa.h>
#import "MFDocumentModel.h"

@class MFPageCanvasView;

@protocol MFPageCanvasViewDelegate <NSObject>
- (void)pageCanvasDidChangeModel:(MFPageCanvasView *)canvas;
- (void)pageCanvas:(MFPageCanvasView *)canvas didSelectElement:(MFElement *)element;
@end

@interface MFPageCanvasView : NSView
@property (nonatomic, strong) MFDocumentModel *model;
@property (nonatomic) NSInteger pageIndex;
@property (nonatomic) MFDocumentMode mode;
@property (nonatomic, weak) id<MFPageCanvasViewDelegate> delegate;
@property (nonatomic, weak) MFElement *selectedElement;
- (void)reloadFromModel;
- (void)focusField:(MFElement *)field;
@end
