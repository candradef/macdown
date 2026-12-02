#import "MFTemplateStore.h"
#import "MFDocumentModel.h"

@implementation MFTemplateStore

+ (NSURL *)applicationTemplatesDirectory
{
    NSArray *urls = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                         inDomains:NSUserDomainMask];
    NSURL *root = [urls.firstObject URLByAppendingPathComponent:@"MyForms/Templates" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:root withIntermediateDirectories:YES
                                            attributes:nil error:NULL];
    return root;
}

+ (NSURL *)bundledFixturesSampleURL
{
    // Dev/test: Tools/test-fixtures/design/sample-contract.myforms relative to bundle resources or SRCROOT
    NSString *res = [[NSBundle mainBundle] pathForResource:@"sample-contract" ofType:@"myforms"];
    if (res)
        return [NSURL fileURLWithPath:res isDirectory:YES];
    return nil;
}

+ (NSURL *)sampleContractTemplateURL
{
    NSURL *app = [[self applicationTemplatesDirectory]
                  URLByAppendingPathComponent:@"sample-contract.myforms" isDirectory:YES];
    if ([NSFileManager.defaultManager fileExistsAtPath:app.path])
        return app;
    NSURL *bundled = [self bundledFixturesSampleURL];
    if (bundled)
        return bundled;
    return app;
}

+ (BOOL)installSampleContractIfNeeded:(NSError **)error
{
    NSURL *dest = [[self applicationTemplatesDirectory]
                   URLByAppendingPathComponent:@"sample-contract.myforms" isDirectory:YES];
    if ([NSFileManager.defaultManager fileExistsAtPath:
         [dest URLByAppendingPathComponent:MFDocumentPackageFileName].path])
        return YES;

    MFDocumentModel *m = [MFDocumentModel blankLetterDocument];
    m.title = @"Sample Service Contract";
    m.isTemplate = YES;
    m.preferredMode = MFDocumentModeFill;
    MFPage *page = m.pages.firstObject;

    MFElement *title = [m addTextBoxOnPage:page frame:NSMakeRect(72, 72, 468, 36)];
    title.text = @"Service Agreement";
    title.fontSize = 24;
    title.fontName = @"Helvetica-Bold";

    MFElement *body = [m addTextBoxOnPage:page frame:NSMakeRect(72, 120, 468, 80)];
    body.text = @"This agreement is entered into between the Provider and the Client named below. Fill the highlighted fields, then print.";

    [m addTextBoxOnPage:page frame:NSMakeRect(72, 220, 120, 20)].text = @"Client name:";
    MFElement *client = [m addFieldOnPage:page frame:NSMakeRect(200, 216, 340, 28)
                                      key:@"client_name" type:MFFieldTypeText required:YES];
    client.fieldLabel = @"Client name";

    [m addTextBoxOnPage:page frame:NSMakeRect(72, 260, 120, 20)].text = @"Date:";
    MFElement *date = [m addFieldOnPage:page frame:NSMakeRect(200, 256, 200, 28)
                                    key:@"contract_date" type:MFFieldTypeDate required:YES];
    date.fieldLabel = @"Date";

    [m addTextBoxOnPage:page frame:NSMakeRect(72, 310, 400, 20)].text = @"I agree to the terms:";
    MFElement *agree = [m addFieldOnPage:page frame:NSMakeRect(72, 340, 28, 28)
                                     key:@"agreed" type:MFFieldTypeCheckbox required:NO];
    agree.fieldLabel = @"Agreed";

    [m addTextBoxOnPage:page frame:NSMakeRect(72, 400, 120, 20)].text = @"Signature:";
    MFElement *sig = [m addFieldOnPage:page frame:NSMakeRect(200, 390, 340, 48)
                                   key:@"signature" type:MFFieldTypeSignature required:YES];
    sig.fieldLabel = @"Signature";

    MFElement *footer = [m addShapeOnPage:page frame:NSMakeRect(72, 720, 468, 2)];
    footer.fillColor = NSColor.darkGrayColor;
    footer.strokeWidth = 0;

    return [m writeToPackageURL:dest error:error];
}

+ (NSArray<NSURL *> *)availableTemplateURLs
{
    [self installSampleContractIfNeeded:NULL];
    NSMutableArray *urls = [NSMutableArray array];
    NSArray *contents = [NSFileManager.defaultManager contentsOfDirectoryAtURL:[self applicationTemplatesDirectory]
                                                   includingPropertiesForKeys:nil
                                                                      options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                        error:NULL];
    for (NSURL *u in contents) {
        if ([u.pathExtension isEqualToString:MFDocumentExtension])
            [urls addObject:u];
    }
    return urls;
}

@end
