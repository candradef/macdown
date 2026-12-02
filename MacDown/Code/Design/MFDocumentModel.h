//
//  MFDocumentModel.h
//  MacDown / MyForms
//
//  Publisher-style page model with fillable fields (.myforms JSON).
//

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

typedef NS_ENUM(NSInteger, MFDocumentMode) {
    MFDocumentModeDesign = 0,
    MFDocumentModeFill = 1,
};

typedef NS_ENUM(NSInteger, MFElementKind) {
    MFElementKindTextBox = 0,
    MFElementKindImage = 1,
    MFElementKindShape = 2,
    MFElementKindField = 3,
};

typedef NS_ENUM(NSInteger, MFFieldType) {
    MFFieldTypeText = 0,
    MFFieldTypeMultiline = 1,
    MFFieldTypeDate = 2,
    MFFieldTypeCheckbox = 3,
    MFFieldTypeSignature = 4,
};

FOUNDATION_EXPORT NSString * const MFDocumentPackageFileName; // document.json
FOUNDATION_EXPORT NSString * const MFDocumentUTI;
FOUNDATION_EXPORT NSString * const MFDocumentExtension;

@interface MFElement : NSObject <NSCopying>
@property (nonatomic, copy) NSString *elementId;
@property (nonatomic) MFElementKind kind;
@property (nonatomic) NSRect frame; // points, top-left origin in page coords (y down)
@property (nonatomic) NSInteger zIndex;
@property (nonatomic, copy) NSString *text;          // textBox plain / field value
@property (nonatomic, copy) NSString *fontName;
@property (nonatomic) CGFloat fontSize;
@property (nonatomic, copy) NSColor *textColor;
@property (nonatomic, copy) NSColor *fillColor;
@property (nonatomic, copy) NSColor *strokeColor;
@property (nonatomic) CGFloat strokeWidth;
@property (nonatomic) NSTextAlignment alignment;
@property (nonatomic, copy) NSString *imageRelativePath; // under media/
@property (nonatomic, copy) NSString *fieldKey;
@property (nonatomic, copy) NSString *fieldLabel;
@property (nonatomic) MFFieldType fieldType;
@property (nonatomic) BOOL fieldRequired;
- (NSDictionary *)JSONDictionary;
+ (instancetype)elementWithJSONDictionary:(NSDictionary *)dict;
@end

@interface MFPage : NSObject <NSCopying>
@property (nonatomic, copy) NSString *pageId;
@property (nonatomic) NSSize size; // points
@property (nonatomic, strong) NSMutableArray<MFElement *> *elements;
- (NSDictionary *)JSONDictionary;
+ (instancetype)pageWithJSONDictionary:(NSDictionary *)dict;
- (NSArray<MFElement *> *)elementsSortedByZIndex;
@end

@interface MFDocumentModel : NSObject <NSCopying>
@property (nonatomic) MFDocumentMode preferredMode;
@property (nonatomic) BOOL isTemplate;
@property (nonatomic) NSSize pageSize; // default for new pages
@property (nonatomic, strong) NSMutableArray<MFPage *> *pages;
@property (nonatomic, copy) NSString *title;

+ (instancetype)blankLetterDocument;
+ (instancetype)modelWithJSONDictionary:(NSDictionary *)dict;
+ (instancetype)modelWithContentsOfPackageURL:(NSURL *)packageURL error:(NSError **)error;
- (BOOL)writeToPackageURL:(NSURL *)packageURL error:(NSError **)error;
/** Replace title/pages/etc. from a JSON dictionary (used for undo/redo). */
- (void)replaceContentsWithJSONDictionary:(NSDictionary *)dict;

- (MFPage *)addPage;
- (BOOL)removeElement:(MFElement *)element;
- (MFElement *)addTextBoxOnPage:(MFPage *)page frame:(NSRect)frame;
- (MFElement *)addShapeOnPage:(MFPage *)page frame:(NSRect)frame;
- (MFElement *)addFieldOnPage:(MFPage *)page
                        frame:(NSRect)frame
                          key:(NSString *)key
                         type:(MFFieldType)type
                     required:(BOOL)required;
- (MFElement *)addImageOnPage:(MFPage *)page
                        frame:(NSRect)frame
                 relativePath:(NSString *)relativePath;

- (NSArray<MFElement *> *)allFields;
- (NSArray<MFElement *> *)missingRequiredFields;
- (BOOL)hasMissingRequiredFields;

- (NSDictionary *)JSONDictionary;
@end
