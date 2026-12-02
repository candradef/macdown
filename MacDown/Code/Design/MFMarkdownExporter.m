#import "MFMarkdownExporter.h"
#import "MFDocumentModel.h"

@implementation MFMarkdownExporter

+ (NSInteger)headingLevelForFontSize:(CGFloat)size
{
    if (size >= 22) return 1;
    if (size >= 16) return 2;
    if (size >= 13.5) return 3;
    return 0;
}

+ (NSString *)markdownFromModel:(MFDocumentModel *)model
{
    NSMutableString *md = [NSMutableString string];
    BOOL multiPage = model.pages.count > 1;
    NSInteger pageIndex = 1;

    for (MFPage *page in model.pages) {
        if (multiPage)
            [md appendFormat:@"## Page %ld\n\n", (long)pageIndex++];

        NSArray *sorted = [page.elementsSortedByZIndex sortedArrayUsingComparator:
                           ^NSComparisonResult(MFElement *a, MFElement *b) {
            if (a.frame.origin.y < b.frame.origin.y) return NSOrderedAscending;
            if (a.frame.origin.y > b.frame.origin.y) return NSOrderedDescending;
            if (a.frame.origin.x < b.frame.origin.x) return NSOrderedAscending;
            if (a.frame.origin.x > b.frame.origin.x) return NSOrderedDescending;
            return NSOrderedSame;
        }];

        for (MFElement *e in sorted) {
            if (e.kind == MFElementKindTextBox && e.text.length) {
                NSInteger level = [self headingLevelForFontSize:e.fontSize];
                if (level > 0 && [e.text rangeOfString:@"\n"].location == NSNotFound) {
                    NSMutableString *hashes = [NSMutableString string];
                    for (NSInteger i = 0; i < level; i++)
                        [hashes appendString:@"#"];
                    [md appendFormat:@"%@ %@\n\n", hashes, e.text];
                } else {
                    [md appendFormat:@"%@\n\n", e.text];
                }
            } else if (e.kind == MFElementKindField) {
                NSString *label = e.fieldLabel.length ? e.fieldLabel : e.fieldKey;
                NSString *val = e.text ?: @"";
                if (e.fieldType == MFFieldTypeCheckbox)
                    val = ([val isEqualToString:@"1"] ? @"Yes" : @"No");
                [md appendFormat:@"- **%@**: %@\n", label, val];
            }
        }
        if (multiPage)
            [md appendString:@"\n"];
    }
    return md;
}

@end
