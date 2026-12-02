#import "MFMarkdownExporter.h"
#import "MFDocumentModel.h"

@implementation MFMarkdownExporter

+ (NSString *)markdownFromModel:(MFDocumentModel *)model
{
    NSMutableString *md = [NSMutableString string];
    [md appendFormat:@"# %@\n\n", model.title ?: @"Form"];
    NSInteger pageIndex = 1;
    for (MFPage *page in model.pages) {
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
            if (e.kind == MFElementKindTextBox && e.text.length)
                [md appendFormat:@"%@\n\n", e.text];
            else if (e.kind == MFElementKindField) {
                NSString *label = e.fieldLabel.length ? e.fieldLabel : e.fieldKey;
                NSString *val = e.text ?: @"";
                if (e.fieldType == MFFieldTypeCheckbox)
                    val = ([val isEqualToString:@"1"] ? @"Yes" : @"No");
                [md appendFormat:@"- **%@**: %@\n", label, val];
            }
        }
        [md appendString:@"\n"];
    }
    return md;
}

@end
