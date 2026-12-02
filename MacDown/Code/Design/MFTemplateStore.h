#import <Foundation/Foundation.h>

@interface MFTemplateStore : NSObject
+ (NSURL *)applicationTemplatesDirectory;
+ (NSArray<NSURL *> *)availableTemplateURLs;
+ (NSURL *)sampleContractTemplateURL; // bundled or fixtures
+ (BOOL)installSampleContractIfNeeded:(NSError **)error;
@end
