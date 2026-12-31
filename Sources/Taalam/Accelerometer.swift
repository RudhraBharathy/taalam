import Foundation
import IOKit.hid
import OSLog

@MainActor
final class Accelerometer {
    private let device: IOHIDDevice
    private let driver: io_service_t
    private let buffer: UnsafeMutablePointer<UInt8>
    private let previousInterval: NSNumber?
    private let onSample: (SIMD3<Double>, Double) -> Void
    private(set) var lastReport: Double?
    let intervalWarning: String?

    init(onSample: @escaping (SIMD3<Double>, Double) -> Void) throws {
        self.onSample = onSample
        let properties = ["Transport": "SPU", "PrimaryUsagePage": 0xff00, "PrimaryUsage": 3] as CFDictionary
        func match(_ type: String) -> io_service_t {
            let query = ["IOProviderClass": type, "IOPropertyMatch": properties] as CFDictionary
            return IOServiceGetMatchingService(kIOMainPortDefault, query)
        }

        let service = match("AppleSPUHIDDevice")
        guard service != 0 else { throw SensorError.missing }
        defer { IOObjectRelease(service) }
        guard let device = IOHIDDeviceCreate(nil, service) else { throw SensorError.missing }
        let status = IOHIDDeviceOpen(device, 0)
        guard status == kIOReturnSuccess else { throw SensorError.open(status) }
        self.device = device
        buffer = .allocate(capacity: 22)
        var iterator: io_iterator_t = 0
        var matchedDriver: io_service_t = 0
        if IORegistryEntryCreateIterator(service, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iterator) == KERN_SUCCESS {
            defer { IOObjectRelease(iterator) }
            var entry = IOIteratorNext(iterator)
            while entry != 0 {
                if IOObjectConformsTo(entry, "AppleSPUHIDDriver") != 0 {
                    matchedDriver = entry
                    break
                }
                IOObjectRelease(entry)
                entry = IOIteratorNext(iterator)
            }
        }
        driver = matchedDriver
        let key = "ReportInterval" as CFString
        if driver != 0,
           let interval = IORegistryEntryCreateCFProperty(driver, key, nil, 0)?.takeRetainedValue() as? NSNumber {
            if interval.intValue == 1250 {
                previousInterval = nil
                intervalWarning = nil
            } else if IORegistryEntrySetCFProperty(driver, key, 1250 as NSNumber) == kIOReturnSuccess {
                previousInterval = interval
                intervalWarning = nil
            } else {
                previousInterval = nil
                intervalWarning = "Could not set the accelerometer rate. Tap detection may be unreliable."
            }
        } else {
            previousInterval = nil
            intervalWarning = "Could not set the accelerometer rate. Tap detection may be unreliable."
        }

        IOHIDDeviceRegisterInputReportCallback(device, buffer, 22, { context, status, _, _, _, bytes, length in
            guard let context, status == kIOReturnSuccess, length == 22 else { return }
            let sensor = Unmanaged<Accelerometer>.fromOpaque(context).takeUnretainedValue()
            let sample = decode(UnsafeRawPointer(bytes))
            MainActor.assumeIsolated {
                let now = ProcessInfo.processInfo.systemUptime
                sensor.lastReport = now
                sensor.onSample(sample, now)
            }
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    isolated deinit {
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 22, nil, nil)
        IOHIDDeviceClose(device, 0)
        buffer.deallocate()
        if driver != 0 {
            let key = "ReportInterval" as CFString
            if let previousInterval,
               (IORegistryEntryCreateCFProperty(driver, key, nil, 0)?.takeRetainedValue() as? NSNumber)?.intValue == 1250,
               IORegistryEntrySetCFProperty(driver, key, previousInterval) != kIOReturnSuccess {
                Logger().error("Could not restore accelerometer reporting interval")
            }
            IOObjectRelease(driver)
        }
    }

    enum SensorError: LocalizedError {
        case missing, open(IOReturn)

        var errorDescription: String? {
            switch self {
            case .missing: "No compatible MacBook accelerometer found."
            case .open(let status): "Cannot open the accelerometer (IOKit \(status))."
            }
        }
    }
}

// SPU reports store signed Q16.16 acceleration after a six-byte header.
private func decode(_ report: UnsafeRawPointer) -> SIMD3<Double> {
    func axis(_ offset: Int) -> Double {
        Double(Int32(littleEndian: report.loadUnaligned(fromByteOffset: offset, as: Int32.self))) / 65536
    }
    return SIMD3(axis(6), axis(10), axis(14))
}
