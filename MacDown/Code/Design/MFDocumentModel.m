//
//  MFDocumentModel.m
//  MacDown / MyForms
//

#import "MFDocumentModel.h"

NSString * const MFDocumentPackageFileName = @"document.json";
NSString * const MFDocumentUTI = @"com.candradef.myforms.document";
NSString * const MFDocumentExtension = @"myforms";

static NSString *MFNewId(NSString *prefix)
{
    return [NSString stringWithFormat:@"%@-%@", prefix, NSUUID.UUID.UUIDString];
}

static NSString *MFHexFromColor(NSColor *color)
{
    if (!color)
        return nil;
    NSColor *rgb = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if (!rgb)
        rgb = color;
    return [NSString stringWithFormat:@"#%02X%02X%02X",
            (int)round(rgb.redComponent * 255),
            (int)round(rgb.greenComponent * 255),
            (int)round(rgb.blueComponent * 255)];
}

static NSColor *MFColorFromHex(NSString *hex)
{
    if (hex.length < 7 || ![hex hasPrefix:@"#"])
        return nil;
    unsigned int value = 0;
    NSScanner *scanner = [NSScanner scannerWithString:[hex substringFromIndex:1]];
    [scanner scanHexInt:&value];
    return [NSColor colorWithSRGBRed:((value >> 16) & 0xff) / 255.0
                               green:((value >> 8) & 0xff) / 255.0
                                blue:(value & 0xff) / 255.0
                               alpha:1.0];
}

static NSString *MFKindString(MFElementKind kind)
{
    switch (kind) {
        case MFElementKindImage: return @"image";
        case MFElementKindShape: return @"shape";
        case MFElementKindField: return @"field";
        default: return @"textBox";
    }
}

static MFElementKind MFKindFromString(NSString *s)
{
    if ([s isEqualToString:@"image"]) return MFElementKindImage;
    if ([s isEqualToString:@"shape"]) return MFElementKindShape;
    if ([s isEqualToString:@"field"]) return MFElementKindField;
    return MFElementKindTextBox;
}

static NSString *MFFieldTypeString(MFFieldType t)
{
    switch (t) {
        case MFFieldTypeMultiline: return @"multiline";
        case MFFieldTypeDate: return @"date";
        case MFFieldTypeCheckbox: return @"checkbox";
        case MFFieldTypeSignature: return @"signature";
        default: return @"text";
    }
}

static MFFieldType MFFieldTypeFromString(NSString *s)
{
    if ([s isEqualToString:@"multiline"]) return MFFieldTypeMultiline;
    if ([s isEqualToString:@"date"]) return MFFieldTypeDate;
    if ([s isEqualToString:@"checkbox"]) return MFFieldTypeCheckbox;
    if ([s isEqualToString:@"signature"]) return MFFieldTypeSignature;
    return MFFieldTypeText;
}

@implementation MFElement

- (instancetype)init
{
    self = [super init];
    if (self) {
        _elementId = MFNewId(@"el");
        _fontName = @"Helvetica";
        _fontSize = 12;
        _textColor = NSColor.blackColor;
        _fillColor = NSColor.clearColor;
        _strokeColor = NSColor.lightGrayColor;
        _strokeWidth = 1;
        _alignment = NSTextAlignmentLeft;
        _text = @"";
        _fieldKey = @"";
        _fieldLabel = @"";
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    MFElement *c = [[MFElement allocWithZone:zone] init];
    c.elementId = self.elementId;
    c.kind = self.kind;
    c.frame = self.frame;
    c.zIndex = self.zIndex;
    c.text = self.text;
    c.fontName = self.fontName;
    c.fontSize = self.fontSize;
    c.textColor = self.textColor;
    c.fillColor = self.fillColor;
    c.strokeColor = self.strokeColor;
    c.strokeWidth = self.strokeWidth;
    c.alignment = self.alignment;
    c.imageRelativePath = self.imageRelativePath;
    c.fieldKey = self.fieldKey;
    c.fieldLabel = self.fieldLabel;
    c.fieldType = self.fieldType;
    c.fieldRequired = self.fieldRequired;
    return c;
}

- (NSDictionary *)JSONDictionary
{
    NSMutableDictionary *d = [@{
        @"id": self.elementId ?: @"",
        @"kind": MFKindString(self.kind),
        @"frame": @{
            @"x": @(self.frame.origin.x),
            @"y": @(self.frame.origin.y),
            @"w": @(self.frame.size.width),
            @"h": @(self.frame.size.height),
        },
        @"zIndex": @(self.zIndex),
        @"text": self.text ?: @"",
        @"fontName": self.fontName ?: @"Helvetica",
        @"fontSize": @(self.fontSize),
        @"textColor": MFHexFromColor(self.textColor) ?: @"#000000",
        @"fillColor": MFHexFromColor(self.fillColor) ?: @"#00000000",
        @"strokeColor": MFHexFromColor(self.strokeColor) ?: @"#CCCCCC",
        @"strokeWidth": @(self.strokeWidth),
        @"alignment": @(self.alignment),
    } mutableCopy];
    if (self.imageRelativePath)
        d[@"image"] = self.imageRelativePath;
    if (self.kind == MFElementKindField) {
        d[@"fieldKey"] = self.fieldKey ?: @"";
        d[@"fieldLabel"] = self.fieldLabel ?: @"";
        d[@"fieldType"] = MFFieldTypeString(self.fieldType);
        d[@"required"] = @(self.fieldRequired);
        d[@"value"] = self.text ?: @"";
    }
    return d;
}

+ (instancetype)elementWithJSONDictionary:(NSDictionary *)dict
{
    MFElement *e = [[MFElement alloc] init];
    e.elementId = dict[@"id"] ?: MFNewId(@"el");
    e.kind = MFKindFromString(dict[@"kind"]);
    NSDictionary *f = dict[@"frame"];
    e.frame = NSMakeRect([f[@"x"] doubleValue], [f[@"y"] doubleValue],
                         [f[@"w"] doubleValue], [f[@"h"] doubleValue]);
    e.zIndex = [dict[@"zIndex"] integerValue];
    e.text = dict[@"text"] ?: dict[@"value"] ?: @"";
    e.fontName = dict[@"fontName"] ?: @"Helvetica";
    e.fontSize = [dict[@"fontSize"] doubleValue] ?: 12;
    e.textColor = MFColorFromHex(dict[@"textColor"]) ?: NSColor.blackColor;
    NSColor *fill = MFColorFromHex(dict[@"fillColor"]);
    e.fillColor = fill ?: NSColor.clearColor;
    e.strokeColor = MFColorFromHex(dict[@"strokeColor"]) ?: NSColor.lightGrayColor;
    e.strokeWidth = [dict[@"strokeWidth"] doubleValue];
    e.alignment = [dict[@"alignment"] integerValue];
    e.imageRelativePath = dict[@"image"];
    e.fieldKey = dict[@"fieldKey"] ?: @"";
    e.fieldLabel = dict[@"fieldLabel"] ?: @"";
    e.fieldType = MFFieldTypeFromString(dict[@"fieldType"]);
    e.fieldRequired = [dict[@"required"] boolValue];
    return e;
}

@end

@implementation MFPage

- (instancetype)init
{
    self = [super init];
    if (self) {
        _pageId = MFNewId(@"page");
        _size = NSMakeSize(612, 792); // US Letter
        _elements = [NSMutableArray array];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    MFPage *p = [[MFPage allocWithZone:zone] init];
    p.pageId = self.pageId;
    p.size = self.size;
    p.elements = [[NSMutableArray alloc] initWithArray:self.elements copyItems:YES];
    return p;
}

- (NSArray<MFElement *> *)elementsSortedByZIndex
{
    return [self.elements sortedArrayUsingComparator:^NSComparisonResult(MFElement *a, MFElement *b) {
        if (a.zIndex < b.zIndex) return NSOrderedAscending;
        if (a.zIndex > b.zIndex) return NSOrderedDescending;
        return NSOrderedSame;
    }];
}

- (NSDictionary *)JSONDictionary
{
    NSMutableArray *els = [NSMutableArray array];
    for (MFElement *e in self.elements)
        [els addObject:e.JSONDictionary];
    return @{
        @"id": self.pageId ?: @"",
        @"size": @{ @"w": @(self.size.width), @"h": @(self.size.height) },
        @"elements": els,
    };
}

+ (instancetype)pageWithJSONDictionary:(NSDictionary *)dict
{
    MFPage *p = [[MFPage alloc] init];
    p.pageId = dict[@"id"] ?: MFNewId(@"page");
    NSDictionary *s = dict[@"size"];
    if (s)
        p.size = NSMakeSize([s[@"w"] doubleValue], [s[@"h"] doubleValue]);
    for (NSDictionary *ed in dict[@"elements"] ?: @[])
        [p.elements addObject:[MFElement elementWithJSONDictionary:ed]];
    return p;
}

@end

@implementation MFDocumentModel

+ (instancetype)blankLetterDocument
{
    MFDocumentModel *m = [[MFDocumentModel alloc] init];
    m.preferredMode = MFDocumentModeDesign;
    m.isTemplate = NO;
    m.pageSize = NSMakeSize(612, 792);
    m.title = @"Untitled Form";
    [m addPage];
    return m;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _pages = [NSMutableArray array];
        _pageSize = NSMakeSize(612, 792);
        _title = @"Untitled Form";
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    MFDocumentModel *m = [[MFDocumentModel allocWithZone:zone] init];
    m.preferredMode = self.preferredMode;
    m.isTemplate = self.isTemplate;
    m.pageSize = self.pageSize;
    m.title = self.title;
    m.pages = [[NSMutableArray alloc] initWithArray:self.pages copyItems:YES];
    return m;
}

- (MFPage *)addPage
{
    MFPage *p = [[MFPage alloc] init];
    p.size = self.pageSize;
    [self.pages addObject:p];
    return p;
}

- (BOOL)removeElement:(MFElement *)element
{
    if (!element)
        return NO;
    for (MFPage *page in self.pages) {
        NSUInteger idx = [page.elements indexOfObject:element];
        if (idx != NSNotFound) {
            [page.elements removeObjectAtIndex:idx];
            return YES;
        }
        // Match by id in case of copied identity issues
        for (MFElement *e in [page.elements copy]) {
            if ([e.elementId isEqualToString:element.elementId]) {
                [page.elements removeObject:e];
                return YES;
            }
        }
    }
    return NO;
}

- (NSInteger)nextZIndexOnPage:(MFPage *)page
{
    NSInteger z = 0;
    for (MFElement *e in page.elements)
        z = MAX(z, e.zIndex + 1);
    return z;
}

- (MFElement *)addTextBoxOnPage:(MFPage *)page frame:(NSRect)frame
{
    MFElement *e = [[MFElement alloc] init];
    e.kind = MFElementKindTextBox;
    e.frame = frame;
    e.zIndex = [self nextZIndexOnPage:page];
    e.text = @"Text";
    [page.elements addObject:e];
    return e;
}

- (MFElement *)addShapeOnPage:(MFPage *)page frame:(NSRect)frame
{
    MFElement *e = [[MFElement alloc] init];
    e.kind = MFElementKindShape;
    e.frame = frame;
    e.zIndex = [self nextZIndexOnPage:page];
    e.fillColor = [NSColor colorWithSRGBRed:0.9 green:0.9 blue:0.95 alpha:1];
    e.strokeColor = NSColor.darkGrayColor;
    [page.elements addObject:e];
    return e;
}

- (MFElement *)addFieldOnPage:(MFPage *)page
                        frame:(NSRect)frame
                          key:(NSString *)key
                         type:(MFFieldType)type
                     required:(BOOL)required
{
    MFElement *e = [[MFElement alloc] init];
    e.kind = MFElementKindField;
    e.frame = frame;
    e.zIndex = [self nextZIndexOnPage:page];
    e.fieldKey = key.length ? key : MFNewId(@"field");
    e.fieldType = type;
    e.fieldRequired = required;
    e.fieldLabel = key ?: @"Field";
    e.fillColor = [NSColor colorWithSRGBRed:1 green:1 blue:0.85 alpha:1];
    e.strokeColor = [NSColor colorWithSRGBRed:0.2 green:0.4 blue:0.8 alpha:1];
    e.text = (type == MFFieldTypeCheckbox) ? @"0" : @"";
    [page.elements addObject:e];
    return e;
}

- (MFElement *)addImageOnPage:(MFPage *)page
                        frame:(NSRect)frame
                 relativePath:(NSString *)relativePath
{
    MFElement *e = [[MFElement alloc] init];
    e.kind = MFElementKindImage;
    e.frame = frame;
    e.zIndex = [self nextZIndexOnPage:page];
    e.imageRelativePath = relativePath;
    [page.elements addObject:e];
    return e;
}

- (NSArray<MFElement *> *)allFields
{
    NSMutableArray *fields = [NSMutableArray array];
    for (MFPage *page in self.pages)
        for (MFElement *e in page.elements)
            if (e.kind == MFElementKindField)
                [fields addObject:e];
    return fields;
}

- (NSArray<MFElement *> *)missingRequiredFields
{
    NSMutableArray *missing = [NSMutableArray array];
    for (MFElement *e in self.allFields) {
        if (!e.fieldRequired)
            continue;
        if (e.fieldType == MFFieldTypeCheckbox)
            continue; // checked or not is still a value
        NSString *v = [e.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (v.length == 0)
            [missing addObject:e];
    }
    return missing;
}

- (BOOL)hasMissingRequiredFields
{
    return self.missingRequiredFields.count > 0;
}

- (NSDictionary *)JSONDictionary
{
    NSMutableArray *pages = [NSMutableArray array];
    for (MFPage *p in self.pages)
        [pages addObject:p.JSONDictionary];
    return @{
        @"version": @1,
        @"title": self.title ?: @"",
        @"isTemplate": @(self.isTemplate),
        @"preferredMode": @(self.preferredMode),
        @"pageSize": @{ @"w": @(self.pageSize.width), @"h": @(self.pageSize.height) },
        @"pages": pages,
    };
}

+ (instancetype)modelWithJSONDictionary:(NSDictionary *)dict
{
    MFDocumentModel *m = [[MFDocumentModel alloc] init];
    [m replaceContentsWithJSONDictionary:dict];
    return m;
}

- (void)replaceContentsWithJSONDictionary:(NSDictionary *)dict
{
    if (![dict isKindOfClass:[NSDictionary class]])
        return;
    self.title = dict[@"title"] ?: @"Untitled Form";
    self.isTemplate = [dict[@"isTemplate"] boolValue];
    self.preferredMode = [dict[@"preferredMode"] integerValue];
    NSDictionary *ps = dict[@"pageSize"];
    if (ps)
        self.pageSize = NSMakeSize([ps[@"w"] doubleValue], [ps[@"h"] doubleValue]);
    [self.pages removeAllObjects];
    for (NSDictionary *pd in dict[@"pages"] ?: @[])
        [self.pages addObject:[MFPage pageWithJSONDictionary:pd]];
    if (self.pages.count == 0)
        [self addPage];
}

+ (instancetype)modelWithContentsOfPackageURL:(NSURL *)packageURL error:(NSError **)error
{
    NSURL *jsonURL = [packageURL URLByAppendingPathComponent:MFDocumentPackageFileName];
    NSData *data = [NSData dataWithContentsOfURL:jsonURL options:0 error:error];
    if (!data)
        return nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    if (![obj isKindOfClass:[NSDictionary class]]) {
        if (error)
            *error = [NSError errorWithDomain:@"MyForms" code:1
                                     userInfo:@{NSLocalizedDescriptionKey: @"Invalid document.json"}];
        return nil;
    }
    return [self modelWithJSONDictionary:obj];
}

- (BOOL)writeToPackageURL:(NSURL *)packageURL error:(NSError **)error
{
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm fileExistsAtPath:packageURL.path]) {
        if (![fm createDirectoryAtURL:packageURL withIntermediateDirectories:YES
                           attributes:nil error:error])
            return NO;
    }
    NSURL *media = [packageURL URLByAppendingPathComponent:@"media" isDirectory:YES];
    if (![fm fileExistsAtPath:media.path])
        [fm createDirectoryAtURL:media withIntermediateDirectories:YES attributes:nil error:NULL];

    NSData *data = [NSJSONSerialization dataWithJSONObject:self.JSONDictionary
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:error];
    if (!data)
        return NO;
    NSURL *jsonURL = [packageURL URLByAppendingPathComponent:MFDocumentPackageFileName];
    return [data writeToURL:jsonURL options:NSDataWritingAtomic error:error];
}

@end
