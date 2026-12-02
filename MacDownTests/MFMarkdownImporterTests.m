#import <XCTest/XCTest.h>
#import "MFMarkdownImporter.h"
#import "MFMarkdownExporter.h"
#import "MFDocumentModel.h"

@interface MFMarkdownImporterTests : XCTestCase
@end

@implementation MFMarkdownImporterTests

- (void)testHeadingsBecomeSeparateTextBoxes
{
    NSString *md = @"# Title\n\nHello body.\n\n## Section\n\nMore text.\n";
    MFDocumentModel *m = [MFMarkdownImporter modelFromMarkdown:md title:@"Doc"];
    XCTAssertEqualObjects(m.title, @"Doc");
    XCTAssertGreaterThanOrEqual(m.pages.count, 1u);
    NSMutableArray *texts = [NSMutableArray array];
    for (MFPage *p in m.pages)
        for (MFElement *e in p.elements)
            if (e.kind == MFElementKindTextBox)
                [texts addObject:e.text];
    XCTAssertTrue([texts containsObject:@"Title"]);
    XCTAssertTrue([texts containsObject:@"Section"]);
    BOOL foundBody = NO;
    for (NSString *t in texts)
        if ([t containsString:@"Hello body"]) foundBody = YES;
    XCTAssertTrue(foundBody);
}

- (void)testEmptyMarkdownStillCreatesPage
{
    MFDocumentModel *m = [MFMarkdownImporter modelFromMarkdown:@"" title:@"Empty"];
    XCTAssertEqual(m.pages.count, 1u);
    XCTAssertGreaterThanOrEqual(m.pages.firstObject.elements.count, 1u);
}

- (void)testFixtureMarkdownConverts
{
    NSString *testsDir = [@(__FILE__) stringByDeletingLastPathComponent];
    NSString *repo = [testsDir stringByDeletingLastPathComponent];
    NSURL *url = [NSURL fileURLWithPath:
                  [repo stringByAppendingPathComponent:@"Tools/test-fixtures/sample-markdown.md"]];
    NSError *error = nil;
    MFDocumentModel *m = [MFMarkdownImporter modelWithContentsOfMarkdownURL:url error:&error];
    XCTAssertNotNil(m, @"%@", error);
    XCTAssertGreaterThan(m.pages.firstObject.elements.count, 0u);
    // Opens in Design so user can edit like Word on the canvas
    XCTAssertEqual(m.preferredMode, MFDocumentModeDesign);
}

- (void)testRoundTripMarkdownToFormToMarkdownKeepsHeadings
{
    NSString *md = @"# Title\n\nHello body.\n\n## Section\n\nMore text.\n";
    MFDocumentModel *m = [MFMarkdownImporter modelFromMarkdown:md title:@"Doc"];
    NSString *out = [MFMarkdownExporter markdownFromModel:m];
    XCTAssertTrue([out containsString:@"# Title"]);
    XCTAssertTrue([out containsString:@"## Section"]);
    XCTAssertTrue([out containsString:@"Hello body"]);
    XCTAssertTrue([out containsString:@"More text"]);
}

- (void)testLongMarkdownCreatesMultiplePages
{
    NSMutableString *md = [NSMutableString stringWithString:@"# Long Doc\n\n"];
    for (NSInteger i = 0; i < 80; i++)
        [md appendFormat:@"Paragraph %ld with enough words to take space on the page when converted into text boxes for MyForms.\n\n", (long)i];
    MFDocumentModel *m = [MFMarkdownImporter modelFromMarkdown:md title:@"Long"];
    XCTAssertGreaterThan(m.pages.count, 1u, @"expected multi-page conversion");
}

- (void)testRemoveElement
{
    MFDocumentModel *m = [MFDocumentModel blankLetterDocument];
    MFElement *box = [m addTextBoxOnPage:m.pages.firstObject frame:NSMakeRect(10, 10, 100, 40)];
    XCTAssertTrue([m removeElement:box]);
    XCTAssertEqual(m.pages.firstObject.elements.count, 0u);
}

@end

