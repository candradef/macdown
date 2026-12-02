#import "MFPrintHTMLRenderer.h"
#import "MFDocumentModel.h"

@implementation MFPrintHTMLRenderer

static NSString *MFEsc(NSString *s)
{
    if (!s) return @"";
    return [[[[[s stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"]
               stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"]
              stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"]
             stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"]
            stringByReplacingOccurrencesOfString:@"\n" withString:@"<br>"];
}

static NSString *MFHex(NSColor *color, NSString *fallback)
{
    if (!color) return fallback;
    NSColor *rgb = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace] ?: color;
    return [NSString stringWithFormat:@"#%02X%02X%02X",
            (int)round(rgb.redComponent * 255),
            (int)round(rgb.greenComponent * 255),
            (int)round(rgb.blueComponent * 255)];
}

+ (NSString *)HTMLStringForModel:(MFDocumentModel *)model packageURL:(NSURL *)packageURL
{
    NSMutableString *html = [NSMutableString string];
    [html appendString:@"<!DOCTYPE html><html><head><meta charset=\"utf-8\">"];
    [html appendString:@"<style>"];
    [html appendString:@"@page { margin: 0; }"];
    [html appendString:@"body { margin: 0; font-family: Helvetica, sans-serif; }"];
    [html appendString:@".page { position: relative; background: white; overflow: hidden; page-break-after: always; }"];
    [html appendString:@".el { position: absolute; box-sizing: border-box; overflow: hidden; }"];
    [html appendString:@".field { border: 1px solid #3366cc; background: #fffff0; padding: 2px 4px; }"];
    [html appendString:@"</style></head><body>"];

    for (MFPage *page in model.pages) {
        [html appendFormat:@"<div class=\"page\" style=\"width:%.0fpt;height:%.0fpt;\">",
         page.size.width, page.size.height];
        for (MFElement *e in page.elementsSortedByZIndex) {
            NSString *cls = (e.kind == MFElementKindField) ? @"el field" : @"el";
            NSString *style = [NSString stringWithFormat:
                @"left:%.1fpt;top:%.1fpt;width:%.1fpt;height:%.1fpt;z-index:%ld;"
                @"font-family:%@;font-size:%.1fpt;color:%@;text-align:%@;",
                e.frame.origin.x, e.frame.origin.y, e.frame.size.width, e.frame.size.height,
                (long)e.zIndex,
                e.fontName ?: @"Helvetica",
                e.fontSize,
                MFHex(e.textColor, @"#000000"),
                (e.alignment == NSTextAlignmentCenter ? @"center" :
                 e.alignment == NSTextAlignmentRight ? @"right" : @"left")];
            if (e.kind == MFElementKindShape) {
                style = [style stringByAppendingFormat:@"background:%@;border:%.1fpt solid %@;",
                         MFHex(e.fillColor, @"#eeeeee"),
                         e.strokeWidth,
                         MFHex(e.strokeColor, @"#666666")];
                [html appendFormat:@"<div class=\"%@\" style=\"%@\"></div>", cls, style];
            } else if (e.kind == MFElementKindImage && e.imageRelativePath) {
                NSString *src = e.imageRelativePath;
                if (packageURL)
                    src = [[packageURL URLByAppendingPathComponent:e.imageRelativePath].path
                           stringByAddingPercentEncodingWithAllowedCharacters:
                           NSCharacterSet.URLPathAllowedCharacterSet];
                [html appendFormat:@"<div class=\"%@\" style=\"%@\"><img src=\"file://%@\" style=\"width:100%%;height:100%%;object-fit:contain;\"></div>",
                 cls, style, src ?: @""];
            } else if (e.kind == MFElementKindField && e.fieldType == MFFieldTypeCheckbox) {
                BOOL on = [e.text isEqualToString:@"1"] || [e.text.lowercaseString isEqualToString:@"true"];
                [html appendFormat:@"<div class=\"%@\" style=\"%@\">%@</div>",
                 cls, style, on ? @"☑" : @"☐"];
            } else {
                NSString *body = MFEsc(e.text);
                if (e.kind == MFElementKindField && e.fieldLabel.length && body.length == 0)
                    body = [NSString stringWithFormat:@"<span style=\"color:#999\">%@</span>",
                            MFEsc(e.fieldLabel)];
                [html appendFormat:@"<div class=\"%@\" style=\"%@\">%@</div>", cls, style, body];
            }
        }
        [html appendString:@"</div>"];
    }
    [html appendString:@"</body></html>"];
    return html;
}

@end
