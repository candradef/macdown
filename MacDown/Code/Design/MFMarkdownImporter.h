#import <Foundation/Foundation.h>
@class MFDocumentModel;

@interface MFMarkdownImporter : NSObject

/** Build an editable MyForms model from markdown source. */
+ (MFDocumentModel *)modelFromMarkdown:(NSString *)markdown title:(NSString *)title;

/** Read a .md/.markdown/.txt file and convert. */
+ (MFDocumentModel *)modelWithContentsOfMarkdownURL:(NSURL *)url error:(NSError **)error;

@end
