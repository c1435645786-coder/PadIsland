#import "PIImageColorExtractor.h"
#import <CoreGraphics/CoreGraphics.h>
#import <math.h>

static void PIRGBToHSV(double r, double g, double b, double *h, double *s, double *v) {
    double maxVal = fmax(r, fmax(g, b));
    double minVal = fmin(r, fmin(g, b));
    double delta = maxVal - minVal;

    *v = maxVal;
    *s = (maxVal > 0.0001) ? (delta / maxVal) : 0.0;

    if (delta < 0.0001) {
        *h = 0.0;
        return;
    }

    double hue = 0.0;
    if (maxVal == r) {
        hue = fmod(((g - b) / delta), 6.0);
    } else if (maxVal == g) {
        hue = ((b - r) / delta) + 2.0;
    } else {
        hue = ((r - g) / delta) + 4.0;
    }
    hue /= 6.0;
    if (hue < 0.0) hue += 1.0;
    *h = hue;
}

@implementation PIImageColorExtractor

+ (dispatch_queue_t)extractionQueue {
    static dispatch_queue_t queue = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        queue = dispatch_queue_create("com.padisland.color-extractor", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

+ (void)extractVibrantColorFromImage:(UIImage *)image
                            fallback:(UIColor *)fallbackColor
                          completion:(void (^)(UIColor *color))completion {
    if (!completion) return;
    if (!image || !image.CGImage) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(fallbackColor);
        });
        return;
    }

    CGImageRef cgImage = CGImageRetain(image.CGImage);

    dispatch_async([self extractionQueue], ^{
        enum { kPIExtractDim = 16, kPIHueBuckets = 12 };
        uint8_t buffer[kPIExtractDim * kPIExtractDim * 4];
        memset(buffer, 0, sizeof(buffer));

        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(
            buffer,
            kPIExtractDim,
            kPIExtractDim,
            8,
            kPIExtractDim * 4,
            colorSpace,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big
        );
        CGColorSpaceRelease(colorSpace);

        UIColor *resultColor = fallbackColor;

        if (ctx) {
            CGContextSetInterpolationQuality(ctx, kCGInterpolationLow);
            CGContextDrawImage(ctx, CGRectMake(0, 0, kPIExtractDim, kPIExtractDim), cgImage);
            CGContextRelease(ctx);

            // 按 12 个色相桶累计加权得分，偏向高饱和且不太暗的像素
            double bucketWeight[kPIHueBuckets] = {0};
            double bucketR[kPIHueBuckets] = {0};
            double bucketG[kPIHueBuckets] = {0};
            double bucketB[kPIHueBuckets] = {0};

            for (size_t i = 0; i < (size_t)(kPIExtractDim * kPIExtractDim); i++) {
                uint8_t a = buffer[i * 4 + 3];
                if (a < 128) continue;

                double r = buffer[i * 4 + 0] / 255.0;
                double g = buffer[i * 4 + 1] / 255.0;
                double b = buffer[i * 4 + 2] / 255.0;

                double h = 0, s = 0, v = 0;
                PIRGBToHSV(r, g, b, &h, &s, &v);

                if (s < 0.22 || v < 0.20) continue;

                int idx = (int)floor(h * kPIHueBuckets) % kPIHueBuckets;
                if (idx < 0) idx = 0;

                double weight = (s * s) * (0.35 + 0.65 * v);
                bucketWeight[idx] += weight;
                bucketR[idx] += r * weight;
                bucketG[idx] += g * weight;
                bucketB[idx] += b * weight;
            }

            int bestIdx = -1;
            double bestWeight = 0.0;
            for (int i = 0; i < kPIHueBuckets; i++) {
                if (bucketWeight[i] > bestWeight) {
                    bestWeight = bucketWeight[i];
                    bestIdx = i;
                }
            }

            if (bestIdx >= 0 && bestWeight > 0.15) {
                double avgR = bucketR[bestIdx] / bestWeight;
                double avgG = bucketG[bestIdx] / bestWeight;
                double avgB = bucketB[bestIdx] / bestWeight;

                double h = 0, s = 0, v = 0;
                PIRGBToHSV(avgR, avgG, avgB, &h, &s, &v);

                // 确保在纯黑灵动岛背景上具备足够亮度与清爽饱和度
                s = fmin(fmax(s, 0.45), 0.90);
                v = fmin(fmax(v, 0.84), 1.00);

                resultColor = [UIColor colorWithHue:h saturation:s brightness:v alpha:1.0];
            }
        }

        CGImageRelease(cgImage);

        dispatch_async(dispatch_get_main_queue(), ^{
            completion(resultColor ?: fallbackColor);
        });
    });
}

@end
