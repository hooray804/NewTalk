// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// The room of a made-up conversation (Scenes.m), with the measures, colours and images of the app's own rooms. It is drawn here from the scene alone:
// no room is opened, nothing is sent. What is typed becomes a line of the scene. Holding a message opens its page.
#import "Scenes.h"
#import <dlfcn.h>
static UIImage *art(NSString *name, NSString *symbol) {   // the app's image; a system symbol where a version does not have it
    static NSBundle *shared; if (!shared) shared = [NSBundle bundleWithPath:[NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"SharedAssets.framework"]] ?: NSBundle.mainBundle;
    return [UIImage imageNamed:name] ?: [UIImage imageNamed:name inBundle:shared compatibleWithTraitCollection:nil] ?: symbol ? [UIImage systemImageNamed:symbol] : nil;
}
static UIColor *rgb(uint32_t v, CGFloat a) { return [UIColor colorWithRed:(v >> 16 & 255) / 255. green:(v >> 8 & 255) / 255. blue:(v & 255) / 255. alpha:a]; }
static UIVisualEffectView *glass(CGFloat radius) {   // the material of the bars: glass from iOS 26 on
    UIVisualEffect *e = nil; Class k = NSClassFromString(@"UIGlassEffect"); if (k) e = [k new]; UIVisualEffectView *v = [[UIVisualEffectView alloc] initWithEffect:e ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
    v.layer.cornerRadius = radius; v.layer.cornerCurve = kCACornerCurveContinuous; v.clipsToBounds = YES; return v;
}
typedef struct { BOOL dark, deep; } KTLook;                // dark: bubbles and bars; deep: the background is dark, so what is written on it is light
static UIColor *ink(KTLook k, CGFloat a) { return k.deep ? rgb(0xF2F2F2, a) : rgb(0x191919, a); }

// One row: a line, with what depends on its neighbours; or the pill with the date before it.
@interface KTShown : NSObject @property (nonatomic) KTLine *line; @property (nonatomic) BOOL date, first, last; @property (nonatomic) CGFloat gap, tall, wide; @end   // tall: its height at the width wide, measured once
@implementation KTShown @end
@interface KTFace : UIImageView @end                       // a profile picture in the app's rounded shape
@implementation KTFace { CAShapeLayer *_line; }
- (void)layoutSubviews {
    [super layoutSubviews]; CGFloat r = self.bounds.size.width / 2, k = r * .680418; CAShapeLayer *m = [CAShapeLayer layer]; UIBezierPath *p = [UIBezierPath bezierPath]; [p moveToPoint:CGPointMake(2 * r, r)];   // the app's own outline: four curves
    [p addCurveToPoint:CGPointMake(r, 2 * r) controlPoint1:CGPointMake(2 * r, r + k) controlPoint2:CGPointMake(r + k, 2 * r)]; [p addCurveToPoint:CGPointMake(0, r) controlPoint1:CGPointMake(r - k, 2 * r) controlPoint2:CGPointMake(0, r + k)];
    [p addCurveToPoint:CGPointMake(r, 0) controlPoint1:CGPointMake(0, r - k) controlPoint2:CGPointMake(r - k, 0)]; [p addCurveToPoint:CGPointMake(2 * r, r) controlPoint1:CGPointMake(r + k, 0) controlPoint2:CGPointMake(2 * r, r - k)];
    [p closePath]; m.path = p.CGPath; self.layer.mask = m; if (!_line) { _line = [CAShapeLayer layer]; _line.fillColor = nil; _line.lineWidth = .5; [self.layer addSublayer:_line]; }
    _line.path = p.CGPath; _line.strokeColor = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark ? rgb(0xFFFFFF, .16) : rgb(0, .08)).CGColor;
}
@end
static NSString *dayOf(NSDate *d) { static NSDateFormatter *f; if (!f) { f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"ko_KR"]; f.dateFormat = @"yyyy년 M월 d일 EEEE"; } return [f stringFromDate:d]; }
static NSString *hourOf(NSDate *d) { static NSDateFormatter *f; if (!f) { f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"ko_KR"]; f.dateFormat = @"a h:mm"; } return [f stringFromDate:d]; }
static NSString *commas(NSInteger n) { return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle]; }

// The app's own measures (BubbleCellWidthMetrics, MediaMessage and CollageMessage .messageCellThumbnailSize): how wide a card, a picture and words may be in a room this wide.
static CGFloat broad(CGFloat w) { return w < 320 ? 170 : w < 375 ? 210 : w < 393 ? 255 : w < 402 ? 273 : w < 430 ? 282 : 310; }
static CGFloat words(CGFloat w) { return (w < 430 ? broad(w) : w - 120) - 27; }
static CGSize pictured(CGSize s, CGFloat most, BOOL film) {
    CGFloat w = s.width, h = s.height, low = 125, tall = floor(most * 16 / 9); if (w < 1 || h < 1) return CGSizeMake(most, most);
    if (w <= low && h <= low) { if (w > h) { w = MIN(most, w / h * low); h = low; } else { h = MIN(tall, h / w * low); w = low; } }
    else if (w > h) { if (w > most) { h = MIN(tall, h / w * most); w = most; } }
    else if (w > most || h >= tall) { if (film) { h = MIN(tall, h / w * most); w = most; } else { CGFloat k = MIN(most / w, tall / h); w *= k; h *= k; } }
    return CGSizeMake(ceil(MAX(low, w)), ceil(MAX(low, h)));
}
static UIImage *fileArt(NSString *name, UIColor **color) {   // the app's own sign for a file and its color, by its name: String.fileTypeIcon, then .iconImageForChat and .iconColorForChat of that
    typedef uint8_t (*Kind)(uint64_t, uint64_t) __attribute__((swiftcall)); typedef void *(*Part)(uint8_t) __attribute__((swiftcall)); static Kind kind; static Part image, tint; static dispatch_once_t t;
    dispatch_once(&t, ^{ kind = (Kind)dlsym(RTLD_DEFAULT, "$sSS10TalkCommonE12fileTypeIconAA04FiledE0Ovg"); image = (Part)dlsym(RTLD_DEFAULT, "$s10TalkCommon12FileTypeIconO16iconImageForChatSo7UIImageCvg"); tint = (Part)dlsym(RTLD_DEFAULT, "$s10TalkCommon12FileTypeIconO16iconColorForChatSo7UIColorCvg"); });
    uint64_t s[2]; if (!kind || !image || !tint || !KTSwiftString(name.lowercaseString, s)) return art(@"msg_file_ico_etc", @"doc"); uint8_t k = kind(s[0], s[1]); KTDropString(s);
    UIColor *c = CFBridgingRelease(tint(k)); if (c) *color = c; return CFBridgingRelease(image(k)) ?: art(@"msg_file_ico_etc", @"doc");
}
static UIImage *sign(NSString *n) { return [UIImage systemImageNamed:n.length ? n : @"doc"] ?: [UIImage systemImageNamed:@"doc"]; }

@interface KTBubble : UITableViewCell - (void)show:(KTShown *)s in:(KTScene *)scene look:(KTLook)k width:(CGFloat)w; @property (nonatomic, readonly) CGFloat need; @end
@implementation KTBubble { UIImageView *_back, *_photo, *_arrow, *_share; UILabel *_text, *_name, *_time, *_left, *_whom, *_source; KTFace *_face; UIView *_pill, *_rule, *_box; }
- (instancetype)initWithStyle:(UITableViewCellStyle)s reuseIdentifier:(NSString *)r {
    if (!(self = [super initWithStyle:s reuseIdentifier:r])) return self; self.backgroundColor = UIColor.clearColor; self.selectionStyle = UITableViewCellSelectionStyleNone; UIView *c = self.contentView;
    _pill = [UIView new]; _pill.layer.cornerCurve = kCACornerCurveContinuous; _back = [UIImageView new]; _photo = [UIImageView new]; _photo.contentMode = UIViewContentModeScaleAspectFill; _photo.clipsToBounds = YES; _photo.layer.cornerRadius = 14; _photo.layer.cornerCurve = kCACornerCurveContinuous; _face = [KTFace new]; _face.contentMode = UIViewContentModeScaleAspectFill; _face.clipsToBounds = YES;
    _arrow = [UIImageView new]; _rule = [UIView new]; _box = [UIView new]; _box.clipsToBounds = YES; _box.layer.cornerCurve = kCACornerCurveContinuous;
    _text = [UILabel new]; _text.numberOfLines = 0; _name = [UILabel new]; _name.font = [UIFont systemFontOfSize:12]; _time = [UILabel new]; _time.font = [UIFont systemFontOfSize:10]; _left = [UILabel new]; _left.font = [UIFont boldSystemFontOfSize:11]; _whom = [UILabel new]; _whom.font = [UIFont boldSystemFontOfSize:12]; _source = [UILabel new]; _source.font = [UIFont systemFontOfSize:12];
    _share = [UIImageView new];
    for (UIView *v in @[_share, _pill, _back, _photo, _box, _face, _text, _whom, _source, _rule, _arrow, _name, _time, _left]) [c addSubview:v]; return self;
}
- (void)put:(UIImage *)m at:(CGRect)r look:(KTLook)k {   // a picture in the box; a grey field with a sign where there is none
    UIImageView *v = [[UIImageView alloc] initWithFrame:r]; v.clipsToBounds = YES; v.contentMode = UIViewContentModeScaleAspectFill; v.image = m; [_box addSubview:v]; if (m) return;
    v.backgroundColor = k.dark ? rgb(0x3A3A3A, 1) : rgb(0xE4E4E4, 1); UIImageView *s = [[UIImageView alloc] initWithImage:sign(@"photo")]; s.tintColor = k.dark ? rgb(0xFFFFFF, .35) : rgb(0, .3); s.contentMode = UIViewContentModeScaleAspectFit; CGFloat z = MIN(28, MIN(r.size.width, r.size.height) / 2); s.frame = CGRectMake((r.size.width - z) / 2, (r.size.height - z) / 2, z, z); [v addSubview:s];
}
- (UILabel *)write:(NSString *)t font:(UIFont *)f color:(UIColor *)c lines:(NSInteger)n at:(CGPoint)p width:(CGFloat)w {
    UILabel *l = [UILabel new]; l.text = t; l.font = f; l.textColor = c; l.numberOfLines = n; CGSize z = [l sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)]; l.frame = CGRectMake(p.x, p.y, MIN(w, ceil(z.width)), ceil(z.height)); [_box addSubview:l]; return l;
}
- (CGSize)fill:(KTLine *)l kind:(NSInteger)kind image:(UIImage *)m look:(KTLook)k most:(CGFloat)most {   // everything that is no bubble of words, in _box
    for (UIView *v in _box.subviews) [v removeFromSuperview]; _box.backgroundColor = nil; _box.layer.cornerRadius = 14; UIColor *ink = k.dark ? rgb(0xF2F2F2, 1) : rgb(0x191919, 1), *soft = [ink colorWithAlphaComponent:.55];
    if (kind == KTSticker) { CGFloat r = 120 / MAX(m.size.width, m.size.height); CGSize z = CGSizeMake(ceil(m.size.width * r), ceil(m.size.height * r)); UIImageView *v = [[UIImageView alloc] initWithImage:m]; v.frame = CGRectMake(0, 0, z.width, z.height); [_box addSubview:v]; _box.layer.cornerRadius = 0; return z; }
    if (kind == KTFilm) {
        CGSize z = m ? pictured(m.size, most, YES) : CGSizeMake(most, ceil(most * 3 / 4)); [self put:m at:CGRectMake(0, 0, z.width, z.height) look:k]; UIView *over = [[UIView alloc] initWithFrame:CGRectMake(0, 0, z.width, z.height)]; over.backgroundColor = rgb(0, .5); [_box addSubview:over];   // the button, and below it how long the video is
        CGFloat y = l.title.length ? floor((z.height - 59.3) / 2) : (z.height - 40) / 2; UIView *d = [[UIView alloc] initWithFrame:CGRectMake((z.width - 40) / 2, y, 40, 40)]; d.backgroundColor = rgb(0, .6); d.layer.cornerRadius = 20; UIImageView *p = [[UIImageView alloc] initWithImage:sign(@"play.fill")]; p.tintColor = UIColor.whiteColor; p.contentMode = UIViewContentModeScaleAspectFit; p.frame = CGRectMake(12, 11.5, 18, 17); [d addSubview:p]; [_box addSubview:d];
        if (l.title.length) { UILabel *t = [self write:l.title font:[UIFont systemFontOfSize:12 weight:UIFontWeightMedium] color:UIColor.whiteColor lines:1 at:CGPointMake(10, y + 45) width:z.width - 20]; t.textAlignment = NSTextAlignmentCenter; t.frame = CGRectMake(10, y + 45, z.width - 20, t.bounds.size.height); } return z;
    }
    if (kind == KTSet) {   // as the app lays them out: two; three with one of them over two places; two rows of two; else rows of three, with pairs at the end
        NSUInteger n = l.photos.count, i = 0; if (n < 2) { UIImage *one = l.photos.firstObject.image; CGSize z = one ? pictured(one.size, most, NO) : CGSizeMake(most, ceil(most * 3 / 4)); [self put:one at:CGRectMake(0, 0, z.width, z.height) look:k]; return z; }
        CGFloat gap = 1, half = (most - gap) / 2, y = 0;
        if (n == 3) {
            UIImage *a = l.photos[0].image, *b = l.photos[1].image, *c = l.photos[2].image; CGFloat far = half + gap; BOOL flat = !a || a.size.width > a.size.height; [self put:a at:flat ? CGRectMake(0, 0, most, half) : CGRectMake(0, 0, half, most) look:k];
            [self put:b at:flat ? CGRectMake(0, far, half, half) : CGRectMake(far, 0, half, half) look:k]; [self put:c at:CGRectMake(far, far, half, half) look:k]; return CGSizeMake(most, most);
        }
        NSUInteger pairs = n == 2 || n == 4 ? n : n % 3 == 0 ? 0 : n % 3 == 1 ? 4 : 2; CGFloat third = (most - 2 * gap) / 3; while (i < n) { BOOL two = i >= n - pairs; NSUInteger in = two ? 2 : 3; CGFloat a = two ? half : third, h = n == 2 || n == 4 ? half : third; for (NSUInteger j = 0; j < in && i < n; j++, i++) [self put:l.photos[i].image at:CGRectMake(j * (a + gap), y, a, h) look:k]; y += h + gap; }
        return CGSizeMake(most, ceil(y - gap));
    }
    if (KTIsFile(l)) {   // the app's box for a file: its name, until when, how big, and the sign for its kind at the right
        _box.backgroundColor = k.dark ? rgb(0x282828, 1) : UIColor.whiteColor; UIColor *grey = k.dark ? rgb(0xA6A6A6, 1) : rgb(0x767676, 1); CGFloat y = 10, in = most - 80;
        CGFloat (^under)(UILabel *) = ^(UILabel *t) { CGFloat h = t.font.lineHeight; return CGRectGetMinY(t.frame) + h * round(t.bounds.size.height / h); }; UIFont *small = [UIFont systemFontOfSize:13];   // not rounded up, as the app has it
        UILabel *t = [self write:l.title.length ? l.title : @"파일" font:[UIFont systemFontOfSize:15] color:ink lines:3 at:CGPointMake(10, y) width:in]; t.lineBreakMode = NSLineBreakByTruncatingMiddle; y = under(t) + 6;
        for (NSString *t in @[l.text.length ? [@"유효기간  ~" stringByAppendingString:l.text] : @"", l.detail.length ? [@"용량  " stringByAppendingString:l.detail] : @""]) if (t.length) { [self write:t font:small color:grey lines:1 at:CGPointMake(10, y) width:in]; y += 21; }   // lines of 17, 4 apart
        UIView *d = [[UIView alloc] initWithFrame:CGRectMake(most - 62, 10, 52, 52)]; d.backgroundColor = k.dark ? rgb(0xFFFFFF, .08) : rgb(0, .04); d.layer.cornerRadius = 3; d.clipsToBounds = YES; UIColor *tint = ink; UIImageView *v = [[UIImageView alloc] initWithImage:m ?: [fileArt(l.title, &tint) imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]]; v.tintColor = tint; v.contentMode = m ? UIViewContentModeScaleAspectFill : UIViewContentModeScaleAspectFit; v.frame = m ? d.bounds : CGRectMake(6, 6, 40, 40); [d addSubview:v]; [_box addSubview:d];
        return CGSizeMake(most, MAX(72, ceil(y + 6)));
    }
    _box.backgroundColor = k.dark ? rgb(0x282828, 1) : UIColor.whiteColor; CGFloat y = 0, x = 14, in = most - 28;
    if (m) { CGFloat h = MIN(most * m.size.height / m.size.width, most); [self put:m at:CGRectMake(0, 0, most, h) look:k]; y = h; }
    else { UIView *d = [[UIView alloc] initWithFrame:CGRectMake(12, 12, 36, 36)]; d.backgroundColor = k.dark ? rgb(0x3A3A3A, 1) : rgb(0xF2F2F2, 1); d.layer.cornerRadius = 18; UIImageView *v = [[UIImageView alloc] initWithImage:sign(l.mark)]; v.tintColor = ink; v.contentMode = UIViewContentModeScaleAspectFit; v.frame = CGRectMake(9, 9, 18, 18); [d addSubview:v]; [_box addSubview:d]; x = 58; in = most - 72; }
    CGFloat top = y + 12, t = top; if (l.title.length) t = CGRectGetMaxY([self write:l.title font:[UIFont systemFontOfSize:14 weight:UIFontWeightMedium] color:ink lines:3 at:CGPointMake(x, t) width:in].frame) + 3; if (l.detail.length) t = CGRectGetMaxY([self write:l.detail font:[UIFont systemFontOfSize:12] color:soft lines:6 at:CGPointMake(x, t) width:in].frame) + 3;
    if (!m && t - 3 - top < 36) { CGFloat move = floor((36 - (t - 3 - top)) / 2); for (UIView *v in _box.subviews) if ([v isKindOfClass:UILabel.class]) v.frame = CGRectOffset(v.frame, 0, move); t = top + 39; } y = t + 9;
    if (l.text.length) { UIView *r = [[UIView alloc] initWithFrame:CGRectMake(0, y, most, .5)]; r.backgroundColor = [ink colorWithAlphaComponent:.1]; [_box addSubview:r]; y = CGRectGetMaxY([self write:l.text font:[UIFont systemFontOfSize:11] color:soft lines:2 at:CGPointMake(14, y + 8) width:most - 28].frame) + 8; }
    return CGSizeMake(most, y);
}
- (void)show:(KTShown *)s in:(KTScene *)scene look:(KTLook)k width:(CGFloat)w {
    for (UIView *v in self.contentView.subviews) v.hidden = YES; KTLine *l = s.line; CGFloat most = broad(w); BOOL me = l.who == KTMe, mid = s.date || l.who == KTNotice; UIFont *font = [UIFont systemFontOfSize:mid ? 12 : 15]; UIColor *c = mid ? ink(k, 1) : me || !k.dark ? rgb(0x191919, 1) : rgb(0xF2F2F2, 1);
    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new]; p.lineSpacing = mid ? 2 : 1; p.alignment = mid ? NSTextAlignmentCenter : NSTextAlignmentNatural; p.lineBreakStrategy = NSLineBreakStrategyNone; NSDictionary *a = @{NSFontAttributeName: font, NSForegroundColorAttributeName: c, NSParagraphStyleAttributeName: p};
    CGFloat (^up)(CGFloat) = ^(CGFloat x) { return (CGFloat)(ceil(x * 3) / 3); };
    if (mid) {
        NSMutableAttributedString *t = [[NSMutableAttributedString alloc] initWithString:s.date ? dayOf(l.at) : l.text.length ? l.text : @" " attributes:a];
        UIImage *m = s.date ? [UIImage systemImageNamed:@"chevron.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:9 weight:UIImageSymbolWeightMedium]] : nil; CGFloat aw = m ? up(9 * m.size.width / m.size.height) : 0, extra = m ? aw + 6 : 0;
        _text.attributedText = t; CGSize z = [_text sizeThatFits:CGSizeMake(w - 80 - extra, CGFLOAT_MAX)]; if (z.height < font.lineHeight * 1.8) { [t removeAttribute:NSParagraphStyleAttributeName range:NSMakeRange(0, t.length)]; _text.attributedText = t; z = [_text sizeThatFits:CGSizeMake(w - 80 - extra, CGFLOAT_MAX)]; }   // the space between lines would come below a single one too
        CGFloat x = up((w - z.width - extra) / 2); _text.frame = CGRectMake(x, 6, up(z.width), up(z.height)); _pill.frame = CGRectMake(x - 10, 0, up(z.width) + extra + 20, up(z.height) + 12); if (m) { _arrow.image = m; _arrow.tintColor = c; _arrow.frame = CGRectMake(CGRectGetMaxX(_text.frame) + 6, CGRectGetMidY(_text.frame) - 4.5, aw, 9); _arrow.hidden = NO; } _pill.layer.cornerRadius = MIN(14, _pill.bounds.size.height / 2); _pill.backgroundColor = k.deep ? rgb(0xFFFFFF, .08) : rgb(0, .08);
        _text.hidden = _pill.hidden = NO; _need = CGRectGetMaxY(_pill.frame) + s.gap; return;
    }
    CGFloat y = 0, right = w - 10, x = 52;   // the visible edge of a bubble, on either side
    if (!me && s.first) {
        KTPerson *q = l.who < (NSInteger)scene.people.count ? scene.people[l.who] : nil; _face.image = q.photo.image ?: art([NSString stringWithFormat:@"profileNoimg0%ld%@", (long)(l.who + 1) % 3 + 1, k.dark ? @"Dark" : @"Light"], @"person.crop.square.fill"); _face.frame = CGRectMake(10, 0, 34, 34);
        _name.text = q.name.length ? q.name : @"이름 없음"; _name.textColor = ink(k, .85); _name.frame = CGRectMake(51, 0, MIN(w - 71, up([_name sizeThatFits:CGSizeMake(w, 20)].width)), 14); _face.hidden = _name.hidden = NO; y = 18;
    }
    CGRect box; UIImage *m = l.photo.image; NSInteger kind = l.kind; if ((kind == KTSticker && !m) || kind < 0 || kind >= KTKinds) kind = KTTalk;
    if (kind == KTSet || kind == KTFilm || kind == KTSticker || kind == KTCard) {
        KTLook own = k; if (kind == KTCard && [l.mark isEqual:@"square.and.arrow.up"]) own.dark = NO;   // light in the app too, whatever the room is
        CGSize z = [self fill:l kind:kind image:m look:own most:most]; box = CGRectMake(me ? right - z.width : x, y, z.width, z.height); _box.frame = box; _box.hidden = NO;
    } else if (m && kind == KTTalk) {
        CGSize z = pictured(m.size, most, NO); box = CGRectMake(me ? right - z.width : x, y, z.width, z.height); _photo.image = m; _photo.frame = box; _photo.hidden = NO;
    } else {
        NSMutableAttributedString *t = [[NSMutableAttributedString alloc] initWithString:l.text.length ? l.text : kind == KTTalk && l.kind == KTSticker ? @"(이모티콘)" : @" " attributes:a]; CGFloat head = 0, least = 0, in = words(w);
        if (kind == KTQuote) {   // whom and what it answers, one line each, and a rule
            _whom.text = [NSString stringWithFormat:@"%@에게 답장", l.title.length ? l.title : @"이름 없음"]; _source.text = l.detail.length ? [[l.detail componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "] : @" "; _whom.textColor = c; _source.textColor = [c colorWithAlphaComponent:.55];
            head = 51.5; least = MIN(in, up(MAX([_whom sizeThatFits:CGSizeMake(CGFLOAT_MAX, 20)].width, [_source sizeThatFits:CGSizeMake(CGFLOAT_MAX, 20)].width)));
        }
        _text.attributedText = t; CGSize z = [_text sizeThatFits:CGSizeMake(in, CGFLOAT_MAX)]; z = CGSizeMake(MAX(least, up(z.width)), up(z.height)); CGFloat all = MAX(42, z.width + 27), pad = (all - z.width - 27) / 2, tall = z.height + 17 + (head ? head + 3 : 0);
        UIImage *b = art([NSString stringWithFormat:@"chatmsgBubbleText%@%@%@", me ? @"Yellow" : @"White", s.first ? @"Tail" : @"", !me && k.dark ? @"Dark" : @""], nil); _back.frame = box = CGRectMake(me ? w - 3 - all : 45, y, all, tall);
        _back.image = [b resizableImageWithCapInsets:me ? UIEdgeInsetsMake(17, 17, 15, 21) : UIEdgeInsetsMake(17, 22, 15, 16) resizingMode:UIImageResizingModeStretch]; _back.backgroundColor = b ? nil : me ? rgb(0xFEE500, 1) : k.dark ? rgb(0x282828, 1) : UIColor.whiteColor; _back.layer.cornerRadius = b ? 0 : 14;
        CGFloat x = CGRectGetMinX(box) + (me ? 10 : 17) + pad; _text.frame = CGRectMake(x, y + 9 + head, z.width, z.height); _back.hidden = _text.hidden = NO;
        if (head) { _whom.frame = CGRectMake(x, y + 9, z.width, 14.3); _source.frame = CGRectMake(x, y + 24.3, z.width, 15); _rule.frame = CGRectMake(x, y + 50, z.width, .5); _rule.backgroundColor = me || !k.dark ? rgb(0, .12) : rgb(0xFFFFFF, .12); _whom.hidden = _source.hidden = _rule.hidden = NO; }
    }
    if (!_box.hidden ? kind != KTSticker : !_photo.hidden) { _share.image = art(@"chatmsgBtnForward", @"square.and.arrow.up.circle"); _share.frame = CGRectMake(me ? CGRectGetMinX(box) - 45 : CGRectGetMaxX(box) + 16, CGRectGetMidY(box) - 15, 30, 30); _share.hidden = NO; }   // beside what can be passed on
    CGFloat base = CGRectGetMaxY(box), side = me ? CGRectGetMinX(box) - 4 : CGRectGetMaxX(box) + 4;
    void (^put)(UILabel *, CGFloat) = ^(UILabel *t, CGFloat top) { CGSize z = [t sizeThatFits:CGSizeMake(120, 20)]; CGFloat q = up(z.width); t.frame = CGRectMake(me ? side - q : side, top, q, up(z.height)); t.hidden = NO; };
    if (s.last) { _time.text = hourOf(l.at); _time.textColor = k.deep ? rgb(0xFFFFFF, .6) : rgb(0, .5); put(_time, base - 12); }
    if (l.unread) { _left.text = commas(l.unread); _left.textColor = rgb(0xFEE500, 1); put(_left, base - (s.last ? 25 : 13)); }
    _need = base + s.gap;
}
@end

@interface KTSheet : UINavigationController @property (nonatomic, copy) void (^after)(void); @end
@implementation KTSheet - (void)viewDidDisappear:(BOOL)a { [super viewDidDisappear:a]; if (self.isBeingDismissed && _after) _after(); } @end
@interface KTFade : UIView @end                            // the background, fading out under the bars
@implementation KTFade + (Class)layerClass { return CAGradientLayer.class; } @end

@interface KTStage : UIViewController <UITableViewDataSource, UITableViewDelegate, UITextViewDelegate> @property (nonatomic) KTScene *scene; @end
@implementation KTStage { KTLook _look; NSMutableArray<KTShown *> *_rows; UITableView *_table; KTBubble *_ruler; KTFade *_above, *_below; UIView *_bar; UIVisualEffectView *_field; UITextView *_input; UILabel *_hint; UIButton *_plus, *_face, *_sharp, *_send; CGFloat _keys, _width; BOOL _placed; }
- (UIStatusBarStyle)preferredStatusBarStyle { return _look.deep ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent; }
- (UIButton *)button:(UIImage *)m color:(UIColor *)c back:(UIColor *)b name:(NSString *)n size:(CGFloat)z {
    UIButton *x = [UIButton buttonWithType:UIButtonTypeCustom]; UIImageView *v = [[UIImageView alloc] initWithImage:[m imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]]; v.contentMode = UIViewContentModeScaleAspectFit; v.tintColor = c; v.frame = CGRectMake((32 - z) / 2, (32 - z) / 2, z, z); [x addSubview:v]; x.backgroundColor = b; x.layer.cornerRadius = 16; x.accessibilityLabel = n; return x;
}
- (void)viewDidLoad {
    [super viewDidLoad]; _look.dark = _scene.look == 2 || (_scene.look == 0 && UIScreen.mainScreen.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark); _look.deep = _scene.back == 2 || (_look.dark && _scene.back != 1);
    self.overrideUserInterfaceStyle = _look.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight; UIColor *back = @[_look.dark ? rgb(0x080808, 1) : rgb(0xBACEE0, 1), UIColor.whiteColor, UIColor.blackColor, _look.dark ? rgb(0x2B3A30, 1) : rgb(0xA9C9A4, 1), _look.dark ? rgb(0x40303A, 1) : rgb(0xF3C6D3, 1)][MAX(0, MIN(4, _scene.back))]; self.view.backgroundColor = back;
    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain]; _table.backgroundColor = UIColor.clearColor; _table.separatorStyle = UITableViewCellSeparatorStyleNone; _table.dataSource = self; _table.delegate = self; _table.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever; _table.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive; _table.alwaysBounceVertical = YES; _table.estimatedRowHeight = 0; [_table registerClass:KTBubble.class forCellReuseIdentifier:@"b"]; [self.view addSubview:_table];
    [_table addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)]]; UITapGestureRecognizer *t = [[UITapGestureRecognizer alloc] initWithTarget:self.view action:@selector(endEditing:)]; t.cancelsTouchesInView = NO; [_table addGestureRecognizer:t];
    _above = [KTFade new]; _below = [KTFade new]; for (KTFade *f in @[_above, _below]) { f.userInteractionEnabled = NO; CAGradientLayer *g = (id)f.layer; id full = (id)[back colorWithAlphaComponent:.95].CGColor, none = (id)[back colorWithAlphaComponent:0].CGColor; g.colors = f == _above ? @[full, full, none] : @[none, full]; if (f == _above) g.locations = @[@0, @.7, @1]; [self.view addSubview:f]; }
    [self makeBar]; [self makeInput]; _ruler = [[KTBubble alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil]; [self rows];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keys:) name:UIKeyboardWillChangeFrameNotification object:nil];
}
- (void)makeBar {
    UIColor *c = _look.dark ? rgb(0xF2F2F2, 1) : rgb(0x191919, 1); _bar = [UIView new]; [self.view addSubview:_bar]; UIVisualEffectView *l = glass(22), *r = glass(22); l.tag = 1; r.tag = 2; [_bar addSubview:l]; [_bar addSubview:r];
    BOOL counts = _scene.badge > 0; UIImageView *arrow = [[UIImageView alloc] initWithImage:[art(counts ? @"Navigation/navigationBackLeft" : @"Navigation/navigationBackCenter", @"chevron.left") imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]]; arrow.tintColor = c; arrow.contentMode = UIViewContentModeScaleAspectFit; arrow.frame = counts ? CGRectMake(12, 10, 20, 24) : CGRectMake(10, 10, 24, 24); [l.contentView addSubview:arrow];
    CGFloat w = 44; if (counts) { UILabel *n = [UILabel new]; n.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium]; n.textColor = c; n.text = _scene.badge > 999 ? @"999+" : @(_scene.badge).stringValue; [n sizeToFit]; n.frame = CGRectMake(32, 12, ceil(n.bounds.size.width), 20.3); [l.contentView addSubview:n]; w = 44 + ceil(n.bounds.size.width); } l.frame = CGRectMake(16, 0, w, 44);
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom]; b.frame = l.contentView.bounds; b.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; b.accessibilityLabel = @"뒤로"; [b addTarget:self action:@selector(leave) forControlEvents:UIControlEventTouchUpInside]; [l.contentView addSubview:b];
    NSArray *icons = @[art(@"Navigation/navigationSearch", @"magnifyingglass") ?: UIImage.new, art(@"Navigation/navigationMenu", @"line.3.horizontal") ?: UIImage.new]; r.frame = CGRectMake(0, 0, 8 + 40 * icons.count, 44);
    for (NSUInteger i = 0; i < icons.count; i++) { UIImageView *v = [[UIImageView alloc] initWithImage:[icons[i] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]]; v.tintColor = c; v.contentMode = UIViewContentModeScaleAspectFit; v.frame = CGRectMake(12 + 40 * i, 10, 24, 24); [r.contentView addSubview:v]; }
    UILabel *t = [UILabel new]; t.tag = 3; t.font = [UIFont boldSystemFontOfSize:18]; t.textColor = ink(_look, 1); t.text = _scene.shown; [_bar addSubview:t]; UILabel *n = [UILabel new]; n.tag = 4; n.font = t.font; n.textColor = t.textColor; n.text = _scene.group ? @(_scene.crowd ?: _scene.people.count + 1).stringValue : @""; [_bar addSubview:n];
}
- (void)makeInput {
    UIColor *c = _look.dark ? rgb(0xF2F2F2, 1) : rgb(0x191919, 1), *disc = _look.dark ? rgb(0x2E2E2E, 1) : rgb(0xF2F2F2, 1); _field = glass(24); [self.view addSubview:_field]; UIView *v = _field.contentView;
    _plus = [self button:art(@"chatroomInputbarBtnPlusmenu", @"plus") color:c back:disc name:@"메뉴" size:20]; _face = [self button:art(@"chatroomInputbarBtnEmoticonOff", @"face.smiling") color:c back:nil name:@"이모티콘" size:32]; _sharp = [self button:art(@"chatroomInputBtnSharp", @"number") color:c back:disc name:@"샵검색" size:20]; _send = [self button:art(@"chatroomInputbarBtnSend", @"arrow.up") color:rgb(0x191919, 1) back:rgb(0xFEE500, 1) name:@"보내기" size:20]; _send.hidden = YES; [_send addTarget:self action:@selector(send) forControlEvents:UIControlEventTouchUpInside];
    _input = [UITextView new]; _input.backgroundColor = nil; _input.font = [UIFont systemFontOfSize:15]; _input.textColor = c; _input.tintColor = c; _input.textContainerInset = UIEdgeInsetsMake(7, 0, 7, 0); _input.textContainer.lineFragmentPadding = 0; _input.delegate = self; _input.accessibilityLabel = @"메시지 입력"; _hint = [UILabel new]; _hint.text = @"메시지 입력"; _hint.font = _input.font; _hint.textColor = c; _hint.alpha = .4;
    for (UIView *x in @[_plus, _hint, _input, _face, _sharp, _send]) [v addSubview:x];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews]; CGSize z = self.view.bounds.size; UIEdgeInsets s = self.view.safeAreaInsets; _bar.frame = CGRectMake(0, s.top, z.width, 54); UIView *l = [_bar viewWithTag:1], *r = [_bar viewWithTag:2]; UILabel *t = [_bar viewWithTag:3], *n = [_bar viewWithTag:4]; r.frame = CGRectMake(z.width - 16 - r.bounds.size.width, 0, r.bounds.size.width, 44);
    CGFloat from = CGRectGetMaxX(l.frame) + 12, to = CGRectGetMinX(r.frame) - 12, cw = n.text.length ? ceil([n sizeThatFits:z].width) : 0, extra = cw ? cw + 4 : 0, tw = MIN(ceil([t sizeThatFits:z].width), MAX(0, to - from - extra)), x = MIN(MAX(from, (z.width - tw - extra) / 2), to - tw - extra); t.frame = CGRectMake(x, 11, tw, 22); n.frame = CGRectMake(x + tw + 4, 11, cw, 22);
    CGFloat inner = z.width - 40, tall = MAX(32, MIN(104, ceil([_input sizeThatFits:CGSizeMake(inner - 136, CGFLOAT_MAX)].height))), low = _keys > 0 ? _keys + 8 : MAX(8, s.bottom - 6); if (!_input.text.length) tall = 32;
    _field.frame = CGRectMake(20, z.height - low - tall - 16, inner, tall + 16); CGFloat b = tall - 24; _plus.frame = CGRectMake(8, b, 32, 32); _input.frame = CGRectMake(48, 8, inner - 136, tall); _hint.frame = CGRectMake(48, 8, inner - 136, 32); _face.frame = CGRectMake(inner - 80, b, 32, 32); _sharp.frame = _send.frame = CGRectMake(inner - 40, b, 32, 32);
    _table.frame = self.view.bounds; CGFloat under = z.height - CGRectGetMinY(_field.frame) + 6; UIEdgeInsets in = UIEdgeInsetsMake(s.top + 60, 0, under, 0); BOOL end = [self atEnd]; if (!UIEdgeInsetsEqualToEdgeInsets(in, _table.contentInset)) { _table.contentInset = in; _table.verticalScrollIndicatorInsets = in; if (end || !_placed) [self toEnd:NO]; }
    _above.frame = CGRectMake(0, 0, z.width, s.top + 60); _below.frame = CGRectMake(0, z.height - under - 14, z.width, under + 14); if (_width != z.width) { _width = z.width; [_table reloadData]; [_table layoutIfNeeded]; if (!_placed) [self toEnd:NO]; }
}
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; if (!_placed) { [self toEnd:NO]; _placed = YES; } }
- (BOOL)atEnd { return _table.contentOffset.y >= _table.contentSize.height + _table.contentInset.bottom - _table.bounds.size.height - 40; }
- (void)toEnd:(BOOL)a { CGFloat y = _table.contentSize.height + _table.contentInset.bottom - _table.bounds.size.height; [_table setContentOffset:CGPointMake(0, MAX(-_table.contentInset.top, y)) animated:a]; }
- (void)rows {
    _rows = [NSMutableArray array]; NSCalendar *c = NSCalendar.currentCalendar; NSArray<KTLine *> *a = _scene.lines;
    BOOL (^same)(KTLine *, KTLine *) = ^(KTLine *x, KTLine *y) { return (BOOL)(x && y && x.who == y.who && x.who != KTNotice && [c isDate:x.at equalToDate:y.at toUnitGranularity:NSCalendarUnitMinute]); };
    for (NSUInteger i = 0; i < a.count; i++) {
        KTLine *l = a[i], *was = i ? a[i - 1] : nil, *next = i + 1 < a.count ? a[i + 1] : nil;
        if (!was || ![c isDate:was.at inSameDayAsDate:l.at]) { KTShown *d = [KTShown new]; d.line = l; d.date = YES; d.gap = 13; [_rows addObject:d]; }
        KTShown *s = [KTShown new]; s.line = l; s.first = !same(was, l); s.last = !same(l, next); s.gap = !next || next.who == l.who ? 6 : 12; [_rows addObject:s];
    }
}
- (void)redraw:(BOOL)same {   // same: the lines from before are as they were, so their heights hold
    NSArray<KTShown *> *was = _rows; [self rows]; if (same) for (NSUInteger i = 0; i < MIN(was.count, _rows.count); i++) { KTShown *a = was[i], *b = _rows[i]; if (a.line == b.line && a.date == b.date && a.first == b.first && a.last == b.last && a.gap == b.gap) { b.tall = a.tall; b.wide = a.wide; } }
    [_table reloadData]; [_table layoutIfNeeded];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _rows.count; }
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p { KTShown *s = _rows[p.row]; CGFloat w = t.bounds.size.width; if (s.wide != w) { [_ruler show:s in:_scene look:_look width:w]; s.tall = _ruler.need; s.wide = w; } return s.tall; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p { KTBubble *b = [t dequeueReusableCellWithIdentifier:@"b" forIndexPath:p]; [b show:_rows[p.row] in:_scene look:_look width:t.bounds.size.width]; return b; }
- (void)textViewDidChange:(UITextView *)t { BOOL has = t.text.length > 0; _hint.hidden = has; _send.hidden = !has; _sharp.hidden = has; [self.view setNeedsLayout]; }
- (void)send {
    NSString *t = [_input.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; if (!t.length) return; KTLine *l = [KTLine new], *was = _scene.lines.lastObject; l.who = KTMe; l.text = t; l.at = NSDate.date; if (was && [was.at compare:l.at] == NSOrderedDescending) l.at = was.at;   // never before the line above it
    l.unread = _scene.people.count; [_scene.lines addObject:l]; KTSaveScenes(); _input.text = @""; [self textViewDidChange:_input]; [self.view layoutIfNeeded]; [self redraw:YES]; [self toEnd:YES];
}
- (void)keys:(NSNotification *)n {
    if (!self.viewIfLoaded.window || self.presentedViewController) return; CGRect f = [self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil]; CGFloat k = MAX(0, self.view.bounds.size.height - CGRectGetMinY(f)); if (!_input.isFirstResponder) k = 0; if (k == _keys) return; _keys = k; [self.view setNeedsLayout];
    [UIView animateWithDuration:[n.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue] delay:0 options:[n.userInfo[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue] << 16 | UIViewAnimationOptionBeginFromCurrentState animations:^{ [self.view layoutIfNeeded]; } completion:nil];
}
- (void)held:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || self.presentedViewController) return; NSIndexPath *p = [_table indexPathForRowAtPoint:[g locationInView:_table]]; if (!p) return; [self.view endEditing:YES]; KTSheet *s = [[KTSheet alloc] initWithRootViewController:KTMakeLine(_scene, _rows[p.row].line)]; __weak KTStage *w = self; s.after = ^{ [w redraw:NO]; }; [self presentViewController:s animated:YES completion:nil];
}
- (void)leave { [self.view endEditing:YES]; [self dismissViewControllerAnimated:YES completion:nil]; }
@end
UIViewController *KTMakeStage(KTScene *s) { KTStage *v = [KTStage new]; v.scene = s; return v; }
