#pragma once
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>

// Private IOKit API, present on Apple Silicon Macs. It is the only way to reach an
// external monitor's DDC/CI channel there; m1ddc, MonitorControl and Lunar use it too.
typedef CFTypeRef IOAVServiceRef;

extern IOAVServiceRef _Nullable IOAVServiceCreateWithService(CFAllocatorRef _Nullable allocator,
                                                             io_service_t service) CF_RETURNS_RETAINED;
extern IOReturn IOAVServiceReadI2C(IOAVServiceRef _Nonnull service, uint32_t chipAddress,
                                   uint32_t offset, void *_Nonnull buffer, uint32_t size);
extern IOReturn IOAVServiceWriteI2C(IOAVServiceRef _Nonnull service, uint32_t chipAddress,
                                    uint32_t dataAddress, void *_Nonnull buffer, uint32_t size);
