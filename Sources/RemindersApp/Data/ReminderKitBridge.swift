import EventKit
import Foundation
import ObjectiveC.runtime
import RemindersCore

struct ReminderPrivateMetadata: Sendable {
    let tags: [ReminderTag]
    let isFlagged: Bool
    let isUrgent: Bool
    let parentId: String?
    let attachedUrl: URL?
    let mailUrl: URL?
}

struct ReminderPrivateMutations: Sendable {
    var tags: [ReminderTag]?
    var isFlagged: Bool?
    var isUrgent: Bool?

    var isEmpty: Bool {
        tags == nil && isFlagged == nil && isUrgent == nil
    }
}

/// Centralized, ABI-safe, leak-free bridge for private ReminderKit properties backing EKReminder and EKCalendar.
enum ReminderKitBridge {
    // MARK: - Reads

    static func readMetadata(from reminder: EKReminder) -> ReminderPrivateMetadata {
        guard let backing = backingReminder(for: reminder) else {
            return ReminderPrivateMetadata(
                tags: [],
                isFlagged: false,
                isUrgent: false,
                parentId: nil,
                attachedUrl: reminder.url,
                mailUrl: nil
            )
        }

        return ReminderPrivateMetadata(
            tags: readTags(from: backing),
            isFlagged: callScalarBoolGetter("flagged", on: backing),
            isUrgent: callScalarBoolGetter("isUrgentStateEnabledForCurrentUser", on: backing),
            parentId: readParentId(from: backing),
            attachedUrl: readAttachedUrl(from: backing) ?? reminder.url,
            mailUrl: readMailUrl(from: backing)
        )
    }

    static func readReminderOrdering(from calendar: EKCalendar) -> [String]? {
        guard let backing = callObjectGetter("backingObject", on: calendar),
              let listObject = callObjectGetter("_list", on: backing),
              let orderedSet = callObjectGetter("reminderIDsOrdering", on: listObject) as? NSOrderedSet else {
            return nil
        }

        var ordering: [String] = []
        ordering.reserveCapacity(orderedSet.count)
        for element in orderedSet {
            let obj = element as AnyObject
            if let uuid = callObjectGetter("uuid", on: obj) as? UUID {
                ordering.append(uuid.uuidString)
            }
        }
        return ordering.isEmpty ? nil : ordering
    }

    // MARK: - Batched Writes

    /// Applies any requested private ReminderKit mutations in a SINGLE REMSaveRequest commit.
    static func apply(_ mutations: ReminderPrivateMutations, to reminder: EKReminder) throws {
        guard !mutations.isEmpty else { return }

        guard let backing = backingReminder(for: reminder) else {
            throw AppError.privateAPIFailed(
                operation: "reminder update",
                message: "ReminderKit backing object is unavailable."
            )
        }

        let needsTags = mutations.tags.map { Set($0) != Set(readTags(from: backing)) } ?? false
        let needsFlag = mutations.isFlagged.map { $0 != callScalarBoolGetter("flagged", on: backing) } ?? false
        let needsUrgent = mutations.isUrgent.map {
            $0 != callScalarBoolGetter("isUrgentStateEnabledForCurrentUser", on: backing)
        } ?? false

        guard needsTags || needsFlag || needsUrgent else {
            return
        }

        guard let store = callObjectGetter("store", on: backing),
              let saveRequest = allocAndInit("REMSaveRequest", initSelector: "initWithStore:", arg: store),
              let changeItem = callObjectMethod("updateReminder:", on: saveRequest, arg: backing) else {
            throw AppError.privateAPIFailed(
                operation: "save request",
                message: "Could not initialize REMSaveRequest for reminder."
            )
        }

        if needsTags, let newTags = mutations.tags {
            guard let hashtagContext = callObjectGetter("hashtagContext", on: changeItem) else {
                throw AppError.privateAPIFailed(
                    operation: "tags",
                    message: "ReminderKit hashtagContext is unavailable."
                )
            }
            callVoidMethod("removeAllHashtags", on: hashtagContext)
            for tag in newTags {
                guard callAddHashtag(name: tag.name, on: hashtagContext) else {
                    throw AppError.privateAPIFailed(
                        operation: "tags",
                        message: "Failed to add tag '\(tag.name)'."
                    )
                }
            }
        }

        if needsFlag, let isFlagged = mutations.isFlagged {
            guard let flaggedContext = callObjectGetter("flaggedContext", on: changeItem),
                  callScalarBoolSetter("setFlagged:", value: isFlagged, on: flaggedContext) else {
                throw AppError.privateAPIFailed(
                    operation: "flag",
                    message: "ReminderKit flaggedContext setter is unavailable."
                )
            }
        }

        if needsUrgent, let isUrgent = mutations.isUrgent {
            guard let urgentContext = callObjectGetter("urgentAlarmContext", on: changeItem),
                  callScalarBoolSetter(
                      "setIsUrgentStateEnabledForCurrentUser:",
                      value: isUrgent,
                      on: urgentContext
                  ) else {
                throw AppError.privateAPIFailed(
                    operation: "urgent",
                    message: "ReminderKit urgentAlarmContext setter is unavailable."
                )
            }
        }

        try commitSaveRequest(saveRequest)
    }

    // MARK: - Private Field Readers

    private static func backingReminder(for reminder: EKReminder) -> AnyObject? {
        guard let frozen = callObjectGetter("backingObject", on: reminder) else {
            return nil
        }
        return callObjectGetter("_reminder", on: frozen)
    }

    private static func readTags(from backing: AnyObject) -> [ReminderTag] {
        guard let hashtags = callObjectGetter("hashtags", on: backing) as? NSSet else {
            return []
        }
        return hashtags.allObjects
            .compactMap { callObjectGetter("name", on: $0 as AnyObject) as? String }
            .map(ReminderTag.init)
            .sorted()
    }

    private static func readParentId(from backing: AnyObject) -> String? {
        guard let parentObjectID = callObjectGetter("parentReminderID", on: backing),
              let uuid = callObjectGetter("uuid", on: parentObjectID) as? UUID else {
            return nil
        }
        return uuid.uuidString
    }

    private static func readAttachedUrl(from backing: AnyObject) -> URL? {
        guard let attachments = callObjectGetter("attachments", on: backing) as? [AnyObject] else {
            return nil
        }
        for item in attachments {
            guard type(of: item).description() == "REMURLAttachment" else { continue }
            if let url = callObjectGetter("url", on: item) as? URL {
                return url
            }
        }
        return nil
    }

    private static func readMailUrl(from backing: AnyObject) -> URL? {
        guard let userActivity = callObjectGetter("userActivity", on: backing),
              let storageData = callObjectGetter("storage", on: userActivity) as? Data,
              let storageString = String(bytes: storageData, encoding: .utf8),
              storageString.hasPrefix("message:") else {
            return nil
        }
        return URL(string: storageString)
    }

    // MARK: - ABI-Safe Objective-C Runtime Helpers

    /// Invokes a 0-argument Objective-C method returning an autoreleased/unowned object (`@`).
    private static func callObjectGetter(_ selectorName: String, on target: AnyObject) -> AnyObject? {
        let selector = NSSelectorFromString(selectorName)
        guard let method = instanceMethod(for: selector, on: target),
              method_getNumberOfArguments(method) == 2,
              returnTypeCode(of: method) == "@" else {
            return nil
        }
        let imp = method_getImplementation(method)
        typealias GetterFn = @convention(c) (AnyObject, Selector) -> AnyObject?
        let fn = unsafeBitCast(imp, to: GetterFn.self)
        return fn(target, selector)
    }

    /// Invokes a 1-object-argument Objective-C method returning an autoreleased/unowned object (`@`).
    private static func callObjectMethod(
        _ selectorName: String,
        on target: AnyObject,
        arg: AnyObject
    ) -> AnyObject? {
        let selector = NSSelectorFromString(selectorName)
        guard let method = instanceMethod(for: selector, on: target),
              method_getNumberOfArguments(method) == 3,
              returnTypeCode(of: method) == "@" else {
            return nil
        }
        let imp = method_getImplementation(method)
        typealias MethodFn = @convention(c) (AnyObject, Selector, AnyObject) -> AnyObject?
        let fn = unsafeBitCast(imp, to: MethodFn.self)
        return fn(target, selector, arg)
    }

    /// Allocates and initializes a private Objective-C class with proper +1 retain ownership (zero leaks).
    private static func allocAndInit(
        _ className: String,
        initSelector initName: String,
        arg: AnyObject
    ) -> AnyObject? {
        guard let cls = NSClassFromString(className) else { return nil }
        let allocSel = NSSelectorFromString("alloc")
        let initSel = NSSelectorFromString(initName)

        guard let allocMethod = class_getClassMethod(cls, allocSel) else { return nil }
        let allocImp = method_getImplementation(allocMethod)
        typealias AllocFn = @convention(c) (AnyClass, Selector) -> Unmanaged<AnyObject>?
        let allocFn = unsafeBitCast(allocImp, to: AllocFn.self)
        guard let rawAllocated = allocFn(cls, allocSel) else { return nil }

        let allocatedObj = rawAllocated.takeUnretainedValue()
        guard let initMethod = instanceMethod(for: initSel, on: allocatedObj),
              method_getNumberOfArguments(initMethod) == 3 else {
            rawAllocated.release()
            return nil
        }

        let initImp = method_getImplementation(initMethod)
        typealias InitFn = @convention(c) (Unmanaged<AnyObject>, Selector, AnyObject) -> Unmanaged<AnyObject>?
        let initFn = unsafeBitCast(initImp, to: InitFn.self)
        // init consumes rawAllocated's +1 retain and returns a +1 owned instance.
        guard let initialized = initFn(rawAllocated, initSel, arg) else { return nil }
        return initialized.takeRetainedValue()
    }

    /// Invokes a 0-argument Objective-C getter returning a scalar BOOL or integer without reading garbage bits.
    private static func callScalarBoolGetter(_ selectorName: String, on target: AnyObject) -> Bool {
        let selector = NSSelectorFromString(selectorName)
        guard let method = instanceMethod(for: selector, on: target),
              method_getNumberOfArguments(method) == 2 else {
            return false
        }
        let imp = method_getImplementation(method)
        switch returnTypeCode(of: method) {
        case "B":
            typealias Fn = @convention(c) (AnyObject, Selector) -> Bool
            return unsafeBitCast(imp, to: Fn.self)(target, selector)
        case "c", "C":
            typealias Fn = @convention(c) (AnyObject, Selector) -> Int8
            return unsafeBitCast(imp, to: Fn.self)(target, selector) != 0
        case "i", "I":
            typealias Fn = @convention(c) (AnyObject, Selector) -> Int32
            return unsafeBitCast(imp, to: Fn.self)(target, selector) != 0
        case "q", "Q", "l", "L":
            typealias Fn = @convention(c) (AnyObject, Selector) -> Int
            return unsafeBitCast(imp, to: Fn.self)(target, selector) != 0
        default:
            return false
        }
    }

    /// Invokes a 1-scalar-argument Objective-C setter (BOOL or NSInteger) safely after verifying selector & encoding.
    private static func callScalarBoolSetter(
        _ selectorName: String,
        value: Bool,
        on target: AnyObject
    ) -> Bool {
        let selector = NSSelectorFromString(selectorName)
        guard let method = instanceMethod(for: selector, on: target),
              method_getNumberOfArguments(method) == 3 else {
            return false
        }
        let imp = method_getImplementation(method)
        switch argumentTypeCode(of: method, index: 2) {
        case "B":
            typealias Fn = @convention(c) (AnyObject, Selector, Bool) -> Void
            unsafeBitCast(imp, to: Fn.self)(target, selector, value)
            return true
        case "c", "C":
            typealias Fn = @convention(c) (AnyObject, Selector, Int8) -> Void
            unsafeBitCast(imp, to: Fn.self)(target, selector, value ? 1 : 0)
            return true
        case "i", "I":
            typealias Fn = @convention(c) (AnyObject, Selector, Int32) -> Void
            unsafeBitCast(imp, to: Fn.self)(target, selector, value ? 1 : 0)
            return true
        case "q", "Q", "l", "L":
            typealias Fn = @convention(c) (AnyObject, Selector, Int) -> Void
            unsafeBitCast(imp, to: Fn.self)(target, selector, value ? 1 : 0)
            return true
        default:
            return false
        }
    }

    /// Invokes a 0-argument `void` Objective-C method safely (never via NSObject.perform).
    private static func callVoidMethod(_ selectorName: String, on target: AnyObject) {
        let selector = NSSelectorFromString(selectorName)
        guard let method = instanceMethod(for: selector, on: target),
              method_getNumberOfArguments(method) == 2 else {
            return
        }
        let imp = method_getImplementation(method)
        typealias Fn = @convention(c) (AnyObject, Selector) -> Void
        unsafeBitCast(imp, to: Fn.self)(target, selector)
    }

    /// Invokes `-[REMReminderHashtagContextChangeItem addHashtagWithType:name:]` matching its exact return encoding.
    private static func callAddHashtag(name: String, on hashtagContext: AnyObject) -> Bool {
        let selector = NSSelectorFromString("addHashtagWithType:name:")
        guard let method = instanceMethod(for: selector, on: hashtagContext),
              method_getNumberOfArguments(method) == 4 else {
            return false
        }
        let imp = method_getImplementation(method)
        let nsName = name as NSString
        if returnTypeCode(of: method) == "@" {
            typealias Fn = @convention(c) (AnyObject, Selector, Int, NSString) -> AnyObject?
            _ = unsafeBitCast(imp, to: Fn.self)(hashtagContext, selector, 0, nsName)
        } else {
            typealias Fn = @convention(c) (AnyObject, Selector, Int, NSString) -> Void
            unsafeBitCast(imp, to: Fn.self)(hashtagContext, selector, 0, nsName)
        }
        return true
    }

    /// Invokes `-[REMSaveRequest saveSynchronouslyWithError:]` via typed IMP and surfaces any NSError.
    private static func commitSaveRequest(_ saveRequest: AnyObject) throws {
        let selector = NSSelectorFromString("saveSynchronouslyWithError:")
        guard let method = instanceMethod(for: selector, on: saveRequest),
              method_getNumberOfArguments(method) == 3 else {
            throw AppError.privateAPIFailed(
                operation: "commit",
                message: "REMSaveRequest.saveSynchronouslyWithError: selector unavailable."
            )
        }
        let imp = method_getImplementation(method)
        var outError: NSError?
        let succeeded: Bool
        switch returnTypeCode(of: method) {
        case "B":
            typealias Fn = @convention(c) (
                AnyObject,
                Selector,
                AutoreleasingUnsafeMutablePointer<NSError?>?
            ) -> Bool
            succeeded = unsafeBitCast(imp, to: Fn.self)(saveRequest, selector, &outError)
        case "c", "C":
            typealias Fn = @convention(c) (
                AnyObject,
                Selector,
                AutoreleasingUnsafeMutablePointer<NSError?>?
            ) -> Int8
            succeeded = unsafeBitCast(imp, to: Fn.self)(saveRequest, selector, &outError) != 0
        default:
            throw AppError.privateAPIFailed(
                operation: "commit",
                message: "Unexpected return type for saveSynchronouslyWithError:."
            )
        }

        if !succeeded {
            throw AppError.privateAPIFailed(
                operation: "commit",
                message: outError?.localizedDescription ?? "REMSaveRequest failed."
            )
        }
    }

    private static func instanceMethod(for selector: Selector, on target: AnyObject) -> Method? {
        guard target.responds(to: selector),
              let cls = object_getClass(target) else {
            return nil
        }
        return class_getInstanceMethod(cls, selector)
    }

    private static func returnTypeCode(of method: Method) -> String {
        let raw = method_copyReturnType(method)
        defer { free(raw) }
        return String(cString: raw)
    }

    private static func argumentTypeCode(of method: Method, index: UInt32) -> String {
        guard let raw = method_copyArgumentType(method, index) else { return "" }
        defer { free(raw) }
        return String(cString: raw)
    }
}
