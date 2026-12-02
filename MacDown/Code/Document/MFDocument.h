#import <Cocoa/Cocoa.h>
#import "MFDocumentModel.h"

@interface MFDocument : NSDocument
@property (nonatomic, strong) MFDocumentModel *formModel;
@property (nonatomic) MFDocumentMode editingMode;
@end
