//
//  MPMarkdownRenderTests.m
//  MacDown
//
//  Baseline markdown→HTML checks using hoedown (same engine MacDown uses).
//

#import <XCTest/XCTest.h>
#import <hoedown/html.h>
#import <hoedown/document.h>

@interface MPMarkdownRenderTests : XCTestCase
@end

@implementation MPMarkdownRenderTests

static NSString *MPRenderMarkdown(NSString *markdown)
{
    NSData *input = [markdown dataUsingEncoding:NSUTF8StringEncoding];
    hoedown_renderer *renderer = hoedown_html_renderer_new(0, 0);
    hoedown_document *document = hoedown_document_new(
        renderer, HOEDOWN_EXT_TABLES | HOEDOWN_EXT_FENCED_CODE | HOEDOWN_EXT_STRIKETHROUGH,
        16);
    hoedown_buffer *ob = hoedown_buffer_new(64);
    hoedown_document_render(document, ob, input.bytes, input.length);
    NSString *html = [NSString stringWithUTF8String:hoedown_buffer_cstr(ob)];
    hoedown_document_free(document);
    hoedown_buffer_free(ob);
    hoedown_html_renderer_free(renderer);
    return html;
}

- (void)testHeadingsAndEmphasis
{
    NSString *html = MPRenderMarkdown(@"# Title\n\n**bold** and *italic*\n");
    XCTAssertTrue([html containsString:@"<h1>"]);
    XCTAssertTrue([html containsString:@"Title"]);
    XCTAssertTrue([html containsString:@"<strong>bold</strong>"]);
    XCTAssertTrue([html containsString:@"<em>italic</em>"]);
}

- (void)testListsAndBlockquote
{
    NSString *html = MPRenderMarkdown(@"1. one\n2. two\n\n- bullet\n\n> note\n");
    XCTAssertTrue([html containsString:@"<ol>"]);
    XCTAssertTrue([html containsString:@"<ul>"]);
    XCTAssertTrue([html containsString:@"<blockquote>"]);
}

- (void)testFencedCodeAndTable
{
    NSString *md =
        @"```objc\nNSLog(@\"hi\");\n```\n\n"
        @"| A | B |\n|---|---|\n| 1 | 2 |\n";
    NSString *html = MPRenderMarkdown(md);
    XCTAssertTrue([html containsString:@"<pre>"] || [html containsString:@"<code>"]);
    XCTAssertTrue([html containsString:@"<table>"]);
    XCTAssertTrue([html containsString:@"NSLog"]);
}

- (void)testSampleFixtureRendersKeyParts
{
    // MacDownTests/ → repo root → Tools/test-fixtures/
    NSString *testsDir = [@(__FILE__) stringByDeletingLastPathComponent];
    NSString *repoRoot = [testsDir stringByDeletingLastPathComponent];
    NSString *fixture = [repoRoot stringByAppendingPathComponent:
                         @"Tools/test-fixtures/sample-markdown.md"];

    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:fixture],
                  @"missing fixture at %@", fixture);
    NSString *md = [NSString stringWithContentsOfFile:fixture
                                             encoding:NSUTF8StringEncoding
                                                error:NULL];
    XCTAssertTrue(md.length > 0);
    NSString *html = MPRenderMarkdown(md);
    XCTAssertTrue([html containsString:@"Sample Markdown"]);
    XCTAssertTrue([html containsString:@"<table>"]);
    XCTAssertTrue([html containsString:@"code block"] || [html containsString:@"NSLog"]);
}

@end
