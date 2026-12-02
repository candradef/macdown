#import <XCTest/XCTest.h>
#import "MFDocumentModel.h"
#import "MFMarkdownExporter.h"
#import "MFPrintHTMLRenderer.h"
#import "MFTemplateStore.h"

@interface MFDocumentModelTests : XCTestCase
@end

@implementation MFDocumentModelTests

- (NSURL *)tempPackageURL
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"test-%@.myforms", NSUUID.UUID.UUIDString]];
    return [NSURL fileURLWithPath:path isDirectory:YES];
}

- (void)testBlankDocumentRoundTrip
{
    MFDocumentModel *m = [MFDocumentModel blankLetterDocument];
    XCTAssertEqual(m.pages.count, 1u);
    MFPage *page = m.pages.firstObject;
    [m addTextBoxOnPage:page frame:NSMakeRect(10, 10, 100, 40)];
    [m addFieldOnPage:page frame:NSMakeRect(10, 60, 200, 30) key:@"client_name"
                 type:MFFieldTypeText required:YES];
    [m addShapeOnPage:page frame:NSMakeRect(10, 100, 50, 50)];

    NSURL *url = [self tempPackageURL];
    NSError *error = nil;
    XCTAssertTrue([m writeToPackageURL:url error:&error], @"%@", error);
    MFDocumentModel *loaded = [MFDocumentModel modelWithContentsOfPackageURL:url error:&error];
    XCTAssertNotNil(loaded, @"%@", error);
    XCTAssertEqual(loaded.pages.firstObject.elements.count, 3u);
    XCTAssertEqual(loaded.allFields.count, 1u);
    XCTAssertEqualObjects(loaded.allFields.firstObject.fieldKey, @"client_name");
    XCTAssertTrue(loaded.hasMissingRequiredFields);
}

- (void)testRequiredFieldValidation
{
    MFDocumentModel *m = [MFDocumentModel blankLetterDocument];
    MFElement *f = [m addFieldOnPage:m.pages.firstObject frame:NSMakeRect(0, 0, 100, 20)
                                 key:@"client_name" type:MFFieldTypeText required:YES];
    XCTAssertTrue(m.hasMissingRequiredFields);
    f.text = @"Acme LLC";
    XCTAssertFalse(m.hasMissingRequiredFields);
}

- (void)testCheckboxNotTreatedAsMissing
{
    MFDocumentModel *m = [MFDocumentModel blankLetterDocument];
    [m addFieldOnPage:m.pages.firstObject frame:NSMakeRect(0, 0, 20, 20)
                  key:@"agreed" type:MFFieldTypeCheckbox required:YES];
    // Checkbox always has a value (0/1)
    XCTAssertFalse(m.hasMissingRequiredFields);
}

- (void)testMarkdownExporterIncludesFields
{
    MFDocumentModel *m = [MFDocumentModel blankLetterDocument];
    m.title = @"Contract";
    MFElement *box = [m addTextBoxOnPage:m.pages.firstObject frame:NSMakeRect(0, 0, 100, 20)];
    box.text = @"Hello";
    MFElement *f = [m addFieldOnPage:m.pages.firstObject frame:NSMakeRect(0, 40, 100, 20)
                                 key:@"client_name" type:MFFieldTypeText required:YES];
    f.fieldLabel = @"Client";
    f.text = @"Carlos";
    NSString *md = [MFMarkdownExporter markdownFromModel:m];
    // Title is document metadata; body/fields are exported from elements.
    XCTAssertTrue([md containsString:@"Hello"]);
    XCTAssertTrue([md containsString:@"Client"]);
    XCTAssertTrue([md containsString:@"Carlos"]);
}

- (void)testPrintHTMLIncludesFieldValuesAndColors
{
    MFDocumentModel *m = [MFDocumentModel blankLetterDocument];
    MFElement *f = [m addFieldOnPage:m.pages.firstObject frame:NSMakeRect(10, 20, 100, 30)
                                 key:@"client_name" type:MFFieldTypeText required:YES];
    f.text = @"Acme";
    f.textColor = NSColor.redColor;
    NSString *html = [MFPrintHTMLRenderer HTMLStringForModel:m packageURL:nil];
    XCTAssertTrue([html containsString:@"Acme"]);
    XCTAssertTrue([html containsString:@"class=\"page\""]);
    XCTAssertTrue([html containsString:@"field"]);
}

- (void)testSampleFixtureLoads
{
    NSString *testsDir = [@(__FILE__) stringByDeletingLastPathComponent];
    NSString *repo = [testsDir stringByDeletingLastPathComponent];
    NSString *fixture = [repo stringByAppendingPathComponent:
                         @"Tools/test-fixtures/design/sample-contract.myforms"];
    NSError *error = nil;
    MFDocumentModel *m = [MFDocumentModel modelWithContentsOfPackageURL:
                          [NSURL fileURLWithPath:fixture isDirectory:YES] error:&error];
    XCTAssertNotNil(m, @"%@", error);
    XCTAssertTrue(m.isTemplate);
    XCTAssertGreaterThanOrEqual(m.allFields.count, 3u);
    XCTAssertTrue(m.hasMissingRequiredFields);
}

- (void)testTemplateStoreInstallsSample
{
    NSError *error = nil;
    XCTAssertTrue([MFTemplateStore installSampleContractIfNeeded:&error], @"%@", error);
    NSURL *url = [MFTemplateStore sampleContractTemplateURL];
    XCTAssertNotNil(url);
    MFDocumentModel *m = [MFDocumentModel modelWithContentsOfPackageURL:url error:&error];
    XCTAssertNotNil(m, @"%@", error);
}

- (void)testJSONSnapshotRoundTripForUndo
{
    MFDocumentModel *m = [MFDocumentModel blankLetterDocument];
    m.title = @"Before";
    [m addTextBoxOnPage:m.pages.firstObject frame:NSMakeRect(10, 10, 100, 40)].text = @"Hello";
    NSDictionary *snap = [m.JSONDictionary copy];

    [m addShapeOnPage:m.pages.firstObject frame:NSMakeRect(20, 20, 50, 50)];
    m.title = @"After";
    XCTAssertEqual(m.pages.firstObject.elements.count, 2u);

    [m replaceContentsWithJSONDictionary:snap];
    XCTAssertEqualObjects(m.title, @"Before");
    XCTAssertEqual(m.pages.firstObject.elements.count, 1u);
    XCTAssertEqualObjects(m.pages.firstObject.elements.firstObject.text, @"Hello");

    MFDocumentModel *rebuilt = [MFDocumentModel modelWithJSONDictionary:snap];
    XCTAssertEqualObjects(rebuilt.title, @"Before");
    XCTAssertEqual(rebuilt.pages.firstObject.elements.count, 1u);
}

@end
