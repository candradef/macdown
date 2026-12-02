#import "MFMarkdownImporter.h"
#import "MFDocumentModel.h"

@implementation MFMarkdownImporter

+ (MFDocumentModel *)modelFromMarkdown:(NSString *)markdown title:(NSString *)title
{
    MFDocumentModel *model = [MFDocumentModel blankLetterDocument];
    model.title = title.length ? title : @"Converted Form";
    model.isTemplate = NO;
    model.preferredMode = MFDocumentModeDesign;
    [model.pages removeAllObjects];

    NSArray<NSDictionary *> *blocks = [self blocksFromMarkdown:markdown ?: @""];
    if (!blocks.count) {
        MFPage *page = [model addPage];
        MFElement *box = [model addTextBoxOnPage:page frame:NSMakeRect(72, 72, 468, 100)];
        box.text = markdown.length ? markdown : @"Empty document";
        return model;
    }

    const CGFloat margin = 72;
    const CGFloat pageH = model.pageSize.height;
    const CGFloat contentW = model.pageSize.width - margin * 2;
    const CGFloat gap = 12;
    const CGFloat usable = pageH - margin * 2;
    CGFloat y = margin;
    MFPage *page = [model addPage];

    for (NSDictionary *block in blocks) {
        NSString *text = block[@"text"] ?: @"";
        NSInteger level = [block[@"level"] integerValue];
        CGFloat fontSize = 12;
        NSString *fontName = @"Helvetica";
        if (level == 1) { fontSize = 24; fontName = @"Helvetica-Bold"; }
        else if (level == 2) { fontSize = 18; fontName = @"Helvetica-Bold"; }
        else if (level == 3) { fontSize = 14; fontName = @"Helvetica-Bold"; }
        else if (level > 3) { fontSize = 13; fontName = @"Helvetica-Bold"; }

        CGFloat lineH = fontSize * 1.35;
        // Split long bodies into chunks that fit the remaining page, then new pages.
        NSArray<NSString *> *chunks = (level == 0)
            ? [self chunksForText:text lineHeight:lineH maxHeight:usable contentWidth:contentW]
            : @[ text ];

        for (NSString *chunk in chunks) {
            NSUInteger nl = MAX(1u, (NSUInteger)[[chunk componentsSeparatedByCharactersInSet:
                                 [NSCharacterSet newlineCharacterSet]] count]);
            NSUInteger estLines = MAX(nl, (NSUInteger)ceil((double)chunk.length / 70.0));
            CGFloat boxH = MAX(lineH + 8, estLines * lineH + 16);
            boxH = MIN(boxH, usable);

            if (y + boxH > pageH - margin) {
                page = [model addPage];
                y = margin;
            }

            NSRect frame = NSMakeRect(margin, y, contentW, boxH);
            MFElement *el = [model addTextBoxOnPage:page frame:frame];
            el.text = chunk;
            el.fontSize = fontSize;
            el.fontName = fontName;
            el.fillColor = NSColor.clearColor;
            el.strokeWidth = 0;
            y += boxH + gap;
        }
    }
    return model;
}

/** Split plain text into pieces that each fit within maxHeight. */
+ (NSArray<NSString *> *)chunksForText:(NSString *)text
                            lineHeight:(CGFloat)lineH
                             maxHeight:(CGFloat)maxHeight
                          contentWidth:(CGFloat)contentWidth
{
    if (!text.length)
        return @[];
    NSUInteger maxLines = MAX(1u, (NSUInteger)floor((maxHeight - 16) / MAX(lineH, 1)));
    NSArray *paras = [text componentsSeparatedByString:@"\n"];
    NSMutableArray *chunks = [NSMutableArray array];
    __block NSMutableString *current = [NSMutableString string];
    __block NSUInteger lines = 0;

    void (^flush)(void) = ^{
        NSString *t = [current stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length)
            [chunks addObject:t];
        [current setString:@""];
        lines = 0;
    };

    for (NSString *para in paras) {
        NSUInteger paraLines = MAX(1u, (NSUInteger)ceil((double)MAX(para.length, 1) / 70.0));
        if (lines > 0 && lines + paraLines > maxLines)
            flush();
        if (current.length)
            [current appendString:@"\n"];
        [current appendString:para];
        lines += paraLines;
        // Single huge paragraph: hard-split by character budget
        while (lines > maxLines && current.length > 80) {
            NSUInteger cut = MIN(current.length, maxLines * 70);
            // break on space if possible
            NSRange space = [current rangeOfString:@" " options:NSBackwardsSearch
                                             range:NSMakeRange(0, cut)];
            if (space.location != NSNotFound && space.location > 40)
                cut = space.location;
            NSString *head = [[current substringToIndex:cut]
                              stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (head.length)
                [chunks addObject:head];
            NSString *rest = [[current substringFromIndex:cut]
                              stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            [current setString:rest ?: @""];
            lines = MAX(1u, (NSUInteger)ceil((double)current.length / 70.0));
        }
    }
    flush();
    return chunks.count ? chunks : @[ text ];
}

+ (NSArray<NSDictionary *> *)blocksFromMarkdown:(NSString *)markdown
{
    NSMutableArray *blocks = [NSMutableArray array];
    NSArray *lines = [markdown componentsSeparatedByString:@"\n"];
    NSMutableString *body = [NSMutableString string];
    void (^flushBody)(void) = ^{
        NSString *t = [body stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length)
            [blocks addObject:@{ @"level": @0, @"text": t }];
        [body setString:@""];
    };

    for (NSString *rawLine in lines) {
        NSString *line = rawLine;
        NSRegularExpression *re =
            [NSRegularExpression regularExpressionWithPattern:@"^(#{1,6})\\s+(.*)$"
                                                      options:0 error:NULL];
        NSTextCheckingResult *m =
            [re firstMatchInString:line options:0 range:NSMakeRange(0, line.length)];
        if (m) {
            flushBody();
            NSInteger hashes = [line substringWithRange:[m rangeAtIndex:1]].length;
            NSString *title = [line substringWithRange:[m rangeAtIndex:2]];
            [blocks addObject:@{ @"level": @(hashes), @"text": title }];
        } else {
            if (body.length)
                [body appendString:@"\n"];
            [body appendString:line];
        }
    }
    flushBody();
    return blocks;
}

+ (MFDocumentModel *)modelWithContentsOfMarkdownURL:(NSURL *)url error:(NSError **)error
{
    NSString *md = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:error];
    if (!md)
        return nil;
    NSString *title = url.URLByDeletingPathExtension.lastPathComponent;
    return [self modelFromMarkdown:md title:title];
}

@end
