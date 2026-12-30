// Copyright (c) 2026 hooray804
// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.
// This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

// Removes the place and shooting information (GPS, date, camera, maker notes, XMP, IPTC) from picture data. No KakaoTalk code involved.
#import "Strip.h"
#import <ImageIO/ImageIO.h>
static NSDictionary *props(CGImageSourceRef s, size_t i) { return CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(s, i, NULL)); }
static id pairID(CGImageSourceRef s) { return props(s, 0)[(id)kCGImagePropertyMakerAppleDictionary][@"17"]; }   // ties a Live Photo's picture to its video
static BOOL dirtyProps(NSDictionary *p) {
    NSDictionary *e = p[(id)kCGImagePropertyExifDictionary], *t = p[(id)kCGImagePropertyTIFFDictionary], *m = p[(id)kCGImagePropertyMakerAppleDictionary], *i = p[(id)kCGImagePropertyIPTCDictionary];
    if (p[(id)kCGImagePropertyGPSDictionary]) return YES;
    for (id k in m) if (![[k description] isEqual:@"17"]) return YES;
    for (id k in @[(id)kCGImagePropertyExifDateTimeOriginal, (id)kCGImagePropertyExifDateTimeDigitized, (id)kCGImagePropertyExifLensModel, (id)kCGImagePropertyExifLensMake, (id)kCGImagePropertyExifExposureTime, (id)kCGImagePropertyExifFNumber, (id)kCGImagePropertyExifUserComment, (id)kCGImagePropertyExifBodySerialNumber, (id)kCGImagePropertyExifCameraOwnerName]) if (e[k]) return YES;
    for (id k in @[(id)kCGImagePropertyTIFFMake, (id)kCGImagePropertyTIFFModel, (id)kCGImagePropertyTIFFDateTime, (id)kCGImagePropertyTIFFSoftware, (id)kCGImagePropertyTIFFArtist, (id)kCGImagePropertyTIFFHostComputer]) if (t[k]) return YES;
    for (id k in @[(id)kCGImagePropertyIPTCCity, (id)kCGImagePropertyIPTCSubLocation, (id)kCGImagePropertyIPTCDateCreated, (id)kCGImagePropertyIPTCByline]) if (i[k]) return YES;
    return NO;
}
static CGImageSourceRef source(NSData *d) CF_RETURNS_RETAINED { return CGImageSourceCreateWithData((__bridge CFDataRef)d, NULL); }
static BOOL dirty(CGImageSourceRef s) { for (size_t i = 0; i < CGImageSourceGetCount(s); i++) if (dirtyProps(props(s, i))) return YES; return NO; }
static BOOL good(CGImageSourceRef a, NSData *out, id pair) {   // same picture size, count and direction, and nothing left
    CGImageSourceRef b = source(out); if (!b) return NO; BOOL ok = CGImageSourceGetCount(a) == CGImageSourceGetCount(b) && CGImageSourceGetCount(b);
    if (ok) { NSDictionary *p = props(a, 0), *q = props(b, 0);
        ok = [p[(id)kCGImagePropertyPixelWidth] isEqual:q[(id)kCGImagePropertyPixelWidth]] && [p[(id)kCGImagePropertyPixelHeight] isEqual:q[(id)kCGImagePropertyPixelHeight]]
            && [p[(id)kCGImagePropertyOrientation] ?: @1 intValue] == [q[(id)kCGImagePropertyOrientation] ?: @1 intValue] && (!pair || [pairID(b) isEqual:pair]) && !dirty(b); }
    CFRelease(b); return ok;
}
NSData *KTStripPhoto(NSData *in, BOOL keepPair, NSString **how) {
    CGImageSourceRef s = source(in); if (!s || !CGImageSourceGetCount(s)) { if (s) CFRelease(s); *how = @"not a picture"; return in; }
    id pair = keepPair ? pairID(s) : nil;
    if (!dirty(s)) { CFRelease(s); *how = @"clean"; return in; }
    CFStringRef type = CGImageSourceGetType(s); size_t n = CGImageSourceGetCount(s); id o = props(s, 0)[(id)kCGImagePropertyOrientation] ?: @1;
    // 1. Copy the picture as it is (no loss), with only the direction as metadata.
    if (!pair) {
        NSMutableData *out = [NSMutableData data]; CGImageDestinationRef d = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)out, type, n, NULL);
        if (d) {
            CGMutableImageMetadataRef m = CGImageMetadataCreateMutable(); CGImageMetadataSetValueMatchingImageProperty(m, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFOrientation, (__bridge CFTypeRef)o);
            BOOL ok = CGImageDestinationCopyImageSource(d, s, (__bridge CFDictionaryRef)@{(id)kCGImageDestinationMetadata: (__bridge id)m, (id)kCGImageDestinationMergeMetadata: @NO, (id)kCGImageMetadataShouldExcludeGPS: @YES}, NULL);
            CFRelease(m); CFRelease(d);
            if (ok && good(s, out, nil)) { CFRelease(s); *how = @"copied"; return out; }
        }
    }
    // 2. Save it again without the metadata.
    NSMutableData *out = [NSMutableData data]; CGImageDestinationRef d = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)out, type, n, NULL); BOOL ok = NO;
    if (d) {
        id z = (id)kCFNull;
        NSDictionary *p = @{(id)kCGImageDestinationLossyCompressionQuality: @0.95, (id)kCGImagePropertyOrientation: o, (id)kCGImagePropertyGPSDictionary: z, (id)kCGImagePropertyExifDictionary: z, (id)kCGImagePropertyTIFFDictionary: z, (id)kCGImagePropertyIPTCDictionary: z, (id)kCGImagePropertyMakerAppleDictionary: z};
        // With a Live Photo pair the old maker notes would be merged in, so start from the decoded picture instead.
        NSDictionary *q = @{(id)kCGImageDestinationLossyCompressionQuality: @0.95, (id)kCGImagePropertyOrientation: o, (id)kCGImagePropertyMakerAppleDictionary: pair ? @{@"17": pair} : z};
        for (size_t i = 0; i < n; i++) {
            CGImageRef g = pair ? CGImageSourceCreateImageAtIndex(s, i, NULL) : NULL;
            if (g) { CGImageDestinationAddImage(d, g, (__bridge CFDictionaryRef)q); CGImageRelease(g); }
            else CGImageDestinationAddImageFromSource(d, s, i, (__bridge CFDictionaryRef)p);
        }
        ok = CGImageDestinationFinalize(d) && good(s, out, pair); CFRelease(d);
    }
    if (ok) { CFRelease(s); *how = @"rewritten"; return out; }
    if (pair) { CFRelease(s); return KTStripPhoto(in, NO, how); }
    // 3. A kind of picture that cannot be written here: make it a JPEG.
    CGImageRef g = n == 1 ? CGImageSourceCreateImageAtIndex(s, 0, NULL) : NULL; out = [NSMutableData data]; ok = NO;
    if (g && (d = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)out, CFSTR("public.jpeg"), 1, NULL))) {
        CGImageDestinationAddImage(d, g, (__bridge CFDictionaryRef)@{(id)kCGImageDestinationLossyCompressionQuality: @0.95, (id)kCGImagePropertyOrientation: o}); ok = CGImageDestinationFinalize(d) && good(s, out, nil); CFRelease(d);
    }
    if (g) CGImageRelease(g);
    CFRelease(s); *how = ok ? @"converted" : @"failed"; return ok ? out : nil;
}
