#import <Foundation/Foundation.h>
@class MFDocumentModel;

@interface MFMarkdownExporter : NSObject
+ (NSString *)markdownFromModel:(MFDocumentModel *)model;
@end
