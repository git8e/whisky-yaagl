//
//  WhiskyIconTemplate.m
//  Whisky
//
//  This file is part of Whisky.
//
//  Whisky is free software: you can redistribute it and/or modify it under the terms
//  of the GNU General Public License as published by the Free Software Foundation,
//  either version 3 of the License, or (at your option) any later version.
//
//  Whisky is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
//  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//  See the GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License along with Whisky.
//  If not, see https://www.gnu.org/licenses/.
//

#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#import <dispatch/dispatch.h>
#import <math.h>
#import <objc/runtime.h>
#import <stdio.h>
#import <stdlib.h>

static const CGFloat kCanvasSize = 1024.0;
static const CGFloat kContentInset = 100.0;
static const CGFloat kSquircleExponent = 4.5;
static const int kSquircleSegments = 2048;
static const CGFloat kInnerFraction = 0.68;
static const CGFloat kLargeInnerFraction = 0.80;
static const CGFloat kTintAmount = 0.07;
static const int kAnalysisPixels = 256;

typedef struct {
    BOOL cornersOpaque;
    CGRect bounds;
    CGFloat averageRed;
    CGFloat averageGreen;
    CGFloat averageBlue;
} IconAnalysis;

static CGImageRef CopyCGImage(NSImage *image) {
    if (!image) {
        return NULL;
    }
    CGRect rect = CGRectMake(0, 0, image.size.width, image.size.height);
    CGImageRef source = [image CGImageForProposedRect:&rect context:nil hints:nil];
    return source ? CGImageRetain(source) : NULL;
}

static IconAnalysis AnalyzeIcon(CGImageRef source) {
    IconAnalysis result = {
        .cornersOpaque = NO,
        .bounds = CGRectMake(0, 0, 1, 1),
        .averageRed = 1,
        .averageGreen = 1,
        .averageBlue = 1
    };

    const size_t size = (size_t)kAnalysisPixels;
    const size_t bytes = size * size * 4;
    uint8_t *data = calloc(1, bytes);
    if (!data) {
        return result;
    }

    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(
        data,
        size,
        size,
        8,
        size * 4,
        colorSpace,
        kCGImageAlphaPremultipliedLast
    );
    CGColorSpaceRelease(colorSpace);
    if (!context) {
        free(data);
        return result;
    }

    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextDrawImage(context, CGRectMake(0, 0, size, size), source);

    #define ALPHA_AT(x, y) data[((y) * size + (x)) * 4 + 3]
    result.cornersOpaque = ALPHA_AT(0, 0) >= 250
        && ALPHA_AT(size - 1, 0) >= 250
        && ALPHA_AT(0, size - 1) >= 250
        && ALPHA_AT(size - 1, size - 1) >= 250;

    size_t minX = size;
    size_t minY = size;
    size_t maxX = 0;
    size_t maxY = 0;
    BOOL hasOpaque = NO;
    CGFloat red = 0;
    CGFloat green = 0;
    CGFloat blue = 0;
    size_t count = 0;

    for (size_t y = 0; y < size; y++) {
        for (size_t x = 0; x < size; x++) {
            uint8_t alpha = ALPHA_AT(x, y);
            if (alpha > 8) {
                minX = MIN(minX, x);
                minY = MIN(minY, y);
                maxX = MAX(maxX, x);
                maxY = MAX(maxY, y);
                hasOpaque = YES;
            }
            if (alpha > 128) {
                size_t index = (y * size + x) * 4;
                red += data[index];
                green += data[index + 1];
                blue += data[index + 2];
                count++;
            }
        }
    }
    #undef ALPHA_AT

    if (hasOpaque) {
        result.bounds = CGRectMake(
            (CGFloat)minX / (CGFloat)size,
            (CGFloat)minY / (CGFloat)size,
            (CGFloat)(maxX - minX + 1) / (CGFloat)size,
            (CGFloat)(maxY - minY + 1) / (CGFloat)size
        );
    }

    CGFloat divisor = (CGFloat)MAX(count, (size_t)1);
    result.averageRed = red / divisor / 255.0;
    result.averageGreen = green / divisor / 255.0;
    result.averageBlue = blue / divisor / 255.0;

    CGContextRelease(context);
    free(data);
    return result;
}

static void DrawWithShadow(CGContextRef context, CGPathRef path, void (^draw)(void)) {
    CGContextSaveGState(context);
    CGContextSetShadowWithColor(
        context,
        CGSizeMake(0, -10),
        24,
        [[NSColor blackColor] colorWithAlphaComponent:0.20].CGColor
    );
    CGContextBeginTransparencyLayer(context, NULL);
    CGContextAddPath(context, path);
    CGContextClip(context);
    draw();
    CGContextEndTransparencyLayer(context);
    CGContextRestoreGState(context);
}

static CGPathRef CreateSquirclePath(CGRect rect) {
    CGMutablePathRef path = CGPathCreateMutable();
    CGFloat horizontal = rect.size.width / 2;
    CGFloat vertical = rect.size.height / 2;
    CGFloat exponent = 2 / kSquircleExponent;
    for (int index = 0; index <= kSquircleSegments; index++) {
        CGFloat angle = (CGFloat)index / (CGFloat)kSquircleSegments * 2 * M_PI;
        CGFloat cosine = cos(angle);
        CGFloat sine = sin(angle);
        CGFloat x = horizontal * (cosine < 0 ? -1 : 1) * pow(fabs(cosine), exponent);
        CGFloat y = vertical * (sine < 0 ? -1 : 1) * pow(fabs(sine), exponent);
        CGPoint point = CGPointMake(CGRectGetMidX(rect) + x, CGRectGetMidY(rect) + y);
        if (index == 0) {
            CGPathMoveToPoint(path, NULL, point.x, point.y);
        } else {
            CGPathAddLineToPoint(path, NULL, point.x, point.y);
        }
    }
    CGPathCloseSubpath(path);
    return path;
}

static void StrokePath(CGContextRef context, CGPathRef path, CGColorRef color, CGFloat width) {
    CGContextSaveGState(context);
    CGContextAddPath(context, path);
    CGContextSetStrokeColorWithColor(context, color);
    CGContextSetLineWidth(context, width);
    CGContextStrokePath(context);
    CGContextRestoreGState(context);
}

static CGImageRef CreateTemplatedIcon(CGImageRef source) {
    IconAnalysis analysis = AnalyzeIcon(source);
    const size_t pixels = (size_t)kCanvasSize;
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(
        NULL,
        pixels,
        pixels,
        8,
        0,
        colorSpace,
        kCGImageAlphaPremultipliedLast
    );
    if (!context) {
        CGColorSpaceRelease(colorSpace);
        return NULL;
    }

    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextSetShouldAntialias(context, true);
    CGContextClearRect(context, CGRectMake(0, 0, kCanvasSize, kCanvasSize));

    CGRect content = CGRectMake(
        kContentInset,
        kContentInset,
        kCanvasSize - kContentInset * 2,
        kCanvasSize - kContentInset * 2
    );
    CGPathRef path = CreateSquirclePath(content);

    if (analysis.cornersOpaque) {
        DrawWithShadow(context, path, ^{
            CGFloat scale = MAX(
                content.size.width / (CGFloat)CGImageGetWidth(source),
                content.size.height / (CGFloat)CGImageGetHeight(source)
            );
            CGFloat width = (CGFloat)CGImageGetWidth(source) * scale;
            CGFloat height = (CGFloat)CGImageGetHeight(source) * scale;
            CGContextDrawImage(
                context,
                CGRectMake(
                    CGRectGetMidX(content) - width / 2,
                    CGRectGetMidY(content) - height / 2,
                    width,
                    height
                ),
                source
            );
        });
        StrokePath(
            context,
            path,
            [[NSColor whiteColor] colorWithAlphaComponent:0.30].CGColor,
            2
        );
    } else {
        CGFloat baseRed = 1 - (1 - analysis.averageRed) * kTintAmount;
        CGFloat baseGreen = 1 - (1 - analysis.averageGreen) * kTintAmount;
        CGFloat baseBlue = 1 - (1 - analysis.averageBlue) * kTintAmount;
        CGFloat baseComponents[4] = {baseRed, baseGreen, baseBlue, 1};
        CGFloat bottomComponents[4] = {baseRed * 0.94, baseGreen * 0.94, baseBlue * 0.94, 1};
        CGColorRef base = CGColorCreate(colorSpace, baseComponents);
        CGColorRef bottom = CGColorCreate(colorSpace, bottomComponents);
        CGFloat locations[2] = {0, 1};
        CGGradientRef gradient = CGGradientCreateWithColors(
            colorSpace,
            (__bridge CFArrayRef)@[(__bridge id)base, (__bridge id)bottom],
            locations
        );

        DrawWithShadow(context, path, ^{
            if (gradient) {
                CGContextDrawLinearGradient(
                    context,
                    gradient,
                    CGPointMake(CGRectGetMidX(content), CGRectGetMaxY(content)),
                    CGPointMake(CGRectGetMidX(content), CGRectGetMinY(content)),
                    0
                );
            } else {
                CGContextSetFillColorWithColor(context, base);
                CGContextFillRect(context, content);
            }
        });
        StrokePath(
            context,
            path,
            [[NSColor whiteColor] colorWithAlphaComponent:0.75].CGColor,
            2
        );

        CGRect bounds = analysis.bounds;
        BOOL hasFullSquareArtwork = bounds.size.width > 0.9 && bounds.size.height > 0.9;
        CGFloat innerFraction = hasFullSquareArtwork ? kLargeInnerFraction : kInnerFraction;
        CGFloat innerSize = content.size.width * innerFraction;
        CGRect inner = CGRectMake(
            CGRectGetMidX(content) - innerSize / 2,
            CGRectGetMidY(content) - innerSize / 2,
            innerSize,
            innerSize
        );
        CGFloat sourceWidth = (CGFloat)CGImageGetWidth(source);
        CGFloat sourceHeight = (CGFloat)CGImageGetHeight(source);
        CGFloat scale = MIN(
            inner.size.width / (bounds.size.width * sourceWidth),
            inner.size.height / (bounds.size.height * sourceHeight)
        );
        CGFloat drawWidth = sourceWidth * scale;
        CGFloat drawHeight = sourceHeight * scale;
        CGFloat boundsCenterX = (CGRectGetMinX(bounds) + bounds.size.width / 2) * drawWidth;
        CGFloat boundsCenterY = (CGRectGetMinY(bounds) + bounds.size.height / 2) * drawHeight;
        CGContextDrawImage(
            context,
            CGRectMake(
                CGRectGetMidX(inner) - boundsCenterX,
                CGRectGetMidY(inner) - boundsCenterY,
                drawWidth,
                drawHeight
            ),
            source
        );

        if (gradient) {
            CGGradientRelease(gradient);
        }
        CGColorRelease(base);
        CGColorRelease(bottom);
    }

    CGImageRef output = CGBitmapContextCreateImage(context);
    CGPathRelease(path);
    CGContextRelease(context);
    CGColorSpaceRelease(colorSpace);
    return output;
}

static void DebugLog(const char *message);

static void SaveDebugImage(CGImageRef image) {
    if (!getenv("WHISKY_ICON_TEMPLATE_DEBUG")) {
        return;
    }
    DebugLog("saving debug image");
    NSString *path = [NSString stringWithFormat:@"/tmp/whisky-icon-template-%d.png", getpid()];
    CGImageDestinationRef destination = CGImageDestinationCreateWithURL(
        (__bridge CFURLRef)[NSURL fileURLWithPath:path],
        CFSTR("public.png"),
        1,
        NULL
    );
    if (!destination) {
        DebugLog("debug destination unavailable");
        return;
    }
    CGImageDestinationAddImage(destination, image, NULL);
    if (CGImageDestinationFinalize(destination)) {
        DebugLog("debug image saved");
    } else {
        DebugLog("debug image finalize failed");
    }
    CFRelease(destination);
}

static void DebugLog(const char *message) {
    if (!getenv("WHISKY_ICON_TEMPLATE_DEBUG")) {
        return;
    }
    FILE *file = fopen("/tmp/whisky-icon-template.log", "a");
    if (!file) {
        return;
    }
    fprintf(file, "[%d] %s\n", getpid(), message);
    fclose(file);
}

static const void *kTemplateAppliedKey = &kTemplateAppliedKey;

static NSImage *TemplateImage(NSImage *image) {
    if (!image) {
        return nil;
    }
    if (objc_getAssociatedObject(image, kTemplateAppliedKey)) {
        return image;
    }

    CGImageRef source = CopyCGImage(image);
    if (!source) {
        return image;
    }
    CGImageRef output = CreateTemplatedIcon(source);
    CGImageRelease(source);
    if (!output) {
        return image;
    }

    SaveDebugImage(output);
    NSImage *result = [[NSImage alloc] initWithCGImage:output size:NSMakeSize(kCanvasSize, kCanvasSize)];
    CGImageRelease(output);
    if (!result) {
        return image;
    }
    objc_setAssociatedObject(result, kTemplateAppliedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

static IMP gOriginalSetApplicationIconImage = NULL;
static BOOL gInstalled = NO;

static void WhiskySetApplicationIconImage(id self, SEL _cmd, NSImage *image) {
    DebugLog("setApplicationIconImage");
    NSImage *templated = TemplateImage(image);
    if (gOriginalSetApplicationIconImage) {
        ((void (*)(id, SEL, NSImage *))gOriginalSetApplicationIconImage)(self, _cmd, templated);
    }
    if (getenv("WHISKY_ICON_TEMPLATE_DEBUG")) {
        NSImage *current = [(NSApplication *)self applicationIconImage];
        if (current) {
            char message[128];
            snprintf(
                message,
                sizeof(message),
                "applicationIconImage %.0fx%.0f",
                current.size.width,
                current.size.height
            );
            DebugLog(message);
        }
    }
}

static void InstallIconTemplate(void) {
    if (gInstalled) {
        return;
    }
    Class applicationClass = objc_getClass("NSApplication");
    if (!applicationClass) {
        DebugLog("NSApplication unavailable");
        return;
    }
    Method method = class_getInstanceMethod(applicationClass, @selector(setApplicationIconImage:));
    if (!method) {
        DebugLog("setApplicationIconImage: unavailable");
        return;
    }
    gOriginalSetApplicationIconImage = method_getImplementation(method);
    method_setImplementation(method, (IMP)WhiskySetApplicationIconImage);
    gInstalled = YES;
    DebugLog("installed");
}

__attribute__((constructor))
static void WhiskyIconTemplateInit(void) {
    DebugLog("loaded");
    InstallIconTemplate();
    if (!gInstalled) {
        dispatch_async(dispatch_get_main_queue(), ^{
            InstallIconTemplate();
        });
    }
}
