#import <Cocoa/Cocoa.h>
#import "MFDocumentModel.h"

@interface MFDocument : NSDocument
@property (nonatomic, strong) MFDocumentModel *formModel;
@property (nonatomic) MFDocumentMode editingMode;

/** Create and show a form document from an already-built model (e.g. markdown import). */
+ (MFDocument *)openDocumentWithModel:(MFDocumentModel *)model;

/** Export form content into a new classic MacDown markdown document and show it. */
- (IBAction)openAsMarkdownDocument:(id)sender;
@end

