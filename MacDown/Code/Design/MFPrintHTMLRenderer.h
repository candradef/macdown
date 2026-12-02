#import <Foundation/Foundation.h>
@class MFDocumentModel;

@interface MFPrintHTMLRenderer : NSObject
+ (NSString *)HTMLStringForModel:(MFDocumentModel *)model packageURL:(NSURL *)packageURL;
@end
