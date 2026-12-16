#import "PISystemMonitor.h"
#import <QuartzCore/QuartzCore.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <net/if_dl.h>
#import <mach/mach.h>
#import <mach/mach_host.h>
#import <string.h>

@implementation PISystemMetrics

+ (NSString *)formatSpeedBytesPerSec:(double)bps {
    if (bps < 0) bps = 0;
    double kb = bps / 1024.0;
    if (kb < 1.0) {
        return @"0K/s";
    }
    if (kb < 100.0) {
        return [NSString stringWithFormat:@"%.0fK/s", kb];
    }
    if (kb < 1000.0) {
        return [NSString stringWithFormat:@"%.0fK/s", kb];
    }
    double mb = kb / 1024.0;
    if (mb < 10.0) {
        return [NSString stringWithFormat:@"%.1fM/s", mb];
    }
    return [NSString stringWithFormat:@"%.0fM/s", mb];
}

- (NSString *)formattedDownloadSpeed {
    return [PISystemMetrics formatSpeedBytesPerSec:self.downloadBytesPerSec];
}

- (NSString *)formattedUploadSpeed {
    return [PISystemMetrics formatSpeedBytesPerSec:self.uploadBytesPerSec];
}

- (NSString *)formattedAvailableMemory {
    if (self.availableMemoryMB >= 1024.0) {
        return [NSString stringWithFormat:@"%.2fG", self.availableMemoryMB / 1024.0];
    }
    return [NSString stringWithFormat:@"%.0fM", MAX(0.0, self.availableMemoryMB)];
}

- (UIColor *)memoryStatusColor {
    if (self.availableMemoryMB < 180.0) {
        // 内存吃紧：珊瑚红提醒清理
        return [UIColor colorWithRed:1.00 green:0.40 blue:0.38 alpha:1.0];
    }
    if (self.availableMemoryMB < 360.0) {
        // 内存偏紧：琥珀黄
        return [UIColor colorWithRed:1.00 green:0.74 blue:0.26 alpha:1.0];
    }
    // 内存充裕：清爽翡翠绿
    return [UIColor colorWithRed:0.26 green:0.88 blue:0.58 alpha:1.0];
}

@end

@interface PISystemMonitor () {
    BOOL _hasBaseline;
    uint64_t _lastRxBytes;
    uint64_t _lastTxBytes;
    CFTimeInterval _lastTimestamp;
    double _totalMemoryMB;
}
@end

@implementation PISystemMonitor

+ (instancetype)sharedMonitor {
    static PISystemMonitor *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _totalMemoryMB = (double)[NSProcessInfo processInfo].physicalMemory / (1024.0 * 1024.0);
    }
    return self;
}

- (void)resetSpeedBaseline {
    _hasBaseline = NO;
    _lastRxBytes = 0;
    _lastTxBytes = 0;
    _lastTimestamp = 0;
}

- (BOOL)readPhysicalNetworkBytesRx:(uint64_t *)rxOut tx:(uint64_t *)txOut {
    struct ifaddrs *addrs = NULL;
    if (getifaddrs(&addrs) != 0 || !addrs) {
        return NO;
    }

    uint64_t totalRx = 0;
    uint64_t totalTx = 0;

    for (struct ifaddrs *cursor = addrs; cursor != NULL; cursor = cursor->ifa_next) {
        if (!cursor->ifa_name || !cursor->ifa_addr || !cursor->ifa_data) continue;
        if (cursor->ifa_addr->sa_family != AF_LINK) continue;
        if ((cursor->ifa_flags & IFF_UP) == 0) continue;
        if ((cursor->ifa_flags & IFF_LOOPBACK) != 0) continue;

        // 仅统计物理出口网卡（Wi-Fi/以太网 en* 与蜂窝 pdp_ip*），避免代理/VPN utun* 重复计数
        const char *name = cursor->ifa_name;
        BOOL isPhysical = (strncmp(name, "en", 2) == 0) || (strncmp(name, "pdp_ip", 6) == 0);
        if (!isPhysical) continue;

        const struct if_data *ifData = (const struct if_data *)cursor->ifa_data;
        totalRx += (uint64_t)ifData->ifi_ibytes;
        totalTx += (uint64_t)ifData->ifi_obytes;
    }

    freeifaddrs(addrs);

    if (rxOut) *rxOut = totalRx;
    if (txOut) *txOut = totalTx;
    return YES;
}

- (double)currentAvailableMemoryMB {
    vm_size_t pageSize = 0;
    if (host_page_size(mach_host_self(), &pageSize) != KERN_SUCCESS || pageSize == 0) {
        pageSize = 16384; // arm64 默认 16KB 页
    }

    vm_statistics64_data_t vmStats;
    mach_msg_type_number_t infoCount = HOST_VM_INFO64_COUNT;
    kern_return_t kr = host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)&vmStats, &infoCount);
    if (kr != KERN_SUCCESS) {
        return 0.0;
    }

    // iOS 真实可随时分配/回收的可用内存：空闲页 + 非活跃可回收页
    uint64_t availablePages = (uint64_t)vmStats.free_count + (uint64_t)vmStats.inactive_count;
    uint64_t availableBytes = availablePages * (uint64_t)pageSize;
    return (double)availableBytes / (1024.0 * 1024.0);
}

- (PISystemMetrics *)sampleMetrics {
    PISystemMetrics *metrics = [[PISystemMetrics alloc] init];
    metrics.totalMemoryMB = _totalMemoryMB;
    metrics.availableMemoryMB = [self currentAvailableMemoryMB];

    uint64_t rx = 0, tx = 0;
    CFTimeInterval now = CACurrentMediaTime();

    if ([self readPhysicalNetworkBytesRx:&rx tx:&tx]) {
        if (_hasBaseline) {
            CFTimeInterval dt = now - _lastTimestamp;
            if (dt >= 0.2 && dt <= 10.0) {
                uint64_t dRx = (rx >= _lastRxBytes) ? (rx - _lastRxBytes) : 0;
                uint64_t dTx = (tx >= _lastTxBytes) ? (tx - _lastTxBytes) : 0;
                metrics.downloadBytesPerSec = (double)dRx / dt;
                metrics.uploadBytesPerSec = (double)dTx / dt;
            }
        }
        _lastRxBytes = rx;
        _lastTxBytes = tx;
        _lastTimestamp = now;
        _hasBaseline = YES;
    }

    return metrics;
}

@end
