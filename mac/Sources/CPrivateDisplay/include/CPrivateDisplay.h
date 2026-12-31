#pragma once
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <stdbool.h>

// Private IOKit API, present on Apple Silicon Macs. It is the only way to reach an
// external monitor's DDC/CI channel there; m1ddc, MonitorControl and Lunar use it too.
typedef CFTypeRef IOAVServiceRef;

extern IOAVServiceRef _Nullable IOAVServiceCreateWithService(CFAllocatorRef _Nullable allocator,
                                                             io_service_t service) CF_RETURNS_RETAINED;
extern IOReturn IOAVServiceReadI2C(IOAVServiceRef _Nonnull service, uint32_t chipAddress,
                                   uint32_t offset, void *_Nonnull buffer, uint32_t size);
extern IOReturn IOAVServiceWriteI2C(IOAVServiceRef _Nonnull service, uint32_t chipAddress,
                                    uint32_t dataAddress, void *_Nonnull buffer, uint32_t size);

/// Night Shift, as set in System Settings or Control Center.
typedef struct {
    bool readable;  ///< False if this macOS no longer answers the private call.
    bool on;        ///< Tinting the screen now.
    bool scheduled; ///< Set to turn on by itself, from sunset to sunrise or at custom times.
} NightShiftState;

extern NightShiftState NightShiftRead(void);
/// Calls the handler, on any thread, whenever Night Shift changes.
extern void NightShiftObserve(void (^_Nonnull handler)(void));
