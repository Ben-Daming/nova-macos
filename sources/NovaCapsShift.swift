//
//  NovaCapsShift.swift
//  Squirrel
//
//  大写锁定开着时单按 Shift：关掉大写锁定，切回中文（nova-macos#27，设置里打开，默认关）。
//
//  CapsShiftTap 只管判断「这次 Shift 是不是单按」，不碰系统和 Rime，可以单独测试。
//  SquirrelInputController 收到 flagsChanged / keyDown 时喂给它，它说 capsOffToChinese 时才动手：
//  关灯（NovaCapsLock.turnOff）、ascii_mode 设成假、这次 Shift 松开不交给 Rime。
//  大写锁定没开、或者设置没打开时，它什么都不记，原来的路径完全不变。
//

import Foundation
import IOKit
import IOKit.hidsystem

struct CapsShiftTap {
  enum Action: Equatable {
    // 照原来的路径处理这个事件。
    case passThrough
    // 单按 Shift 松开：关大写锁定、切中文，这个事件不再交给 Rime。
    case capsOffToChinese
  }

  // 左、右 Shift 的 keyCode（kVK_Shift、kVK_RightShift）。
  static let shiftKeyCodes: Set<UInt16> = [56, 60]
  // 和 ascii_composer 一样：按住超过 500ms 不算单按。
  static let maxDuration: TimeInterval = 0.5

  // 正在等松开的那个 Shift，和按下的时间。
  private(set) var pendingKey: UInt16?
  private var pressTime: TimeInterval = 0
  private var used = false

  // 修饰键变化。keyCode 是事件里变化的那个键，shiftDown 是这次事件后 Shift 是否按着，
  // otherModifiers 是除 Shift 和大写锁定以外有没有别的修饰键按着。
  // swiftlint:disable:next function_parameter_count
  mutating func flagsChanged(keyCode: UInt16, shiftDown: Bool, otherModifiers: Bool,
                             capsOn: Bool, enabled: Bool, time: TimeInterval) -> Action {
    guard Self.shiftKeyCodes.contains(keyCode) else {
      // 别的修饰键（Control、Option、Command、大写锁定）变了：这次 Shift 不算单按。
      if pendingKey != nil { used = true }
      return .passThrough
    }
    if shiftDown {
      if pendingKey == nil {
        if enabled && capsOn && !otherModifiers {
          pendingKey = keyCode
          pressTime = time
          used = false
        }
      } else {
        // 另一个 Shift 也按下了，或者两个 Shift 交替按放（看不出是不是单按）。
        used = true
      }
      return .passThrough
    }
    // 两个 Shift 都松开了。
    guard let key = pendingKey else { return .passThrough }
    if key != keyCode {
      reset()
      return .passThrough
    }
    let tap = !used && capsOn && enabled && !otherModifiers && time - pressTime < Self.maxDuration
    reset()
    return tap ? .capsOffToChinese : .passThrough
  }

  // 按下了别的键（包括 Shift+字母、Shift+方向键）。
  mutating func keyDown() {
    if pendingKey != nil { used = true }
  }

  mutating func reset() {
    pendingKey = nil
    pressTime = 0
    used = false
  }
}

// 硬件大写锁定。用 IOHIDSystem 的公开接口，不需要辅助功能权限，也不需要 root
// （ad-hoc 签名、从没授权过的 app 实测能开连接、能读写）。
enum NovaCapsLock {
  private static var connection: io_connect_t = 0

  private static func connect() -> io_connect_t? {
    if connection != 0 { return connection }
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    var conn: io_connect_t = 0
    let result = IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &conn)
    guard result == KERN_SUCCESS, conn != 0 else {
      print(String(format: "NovaCapsLock: IOServiceOpen failed 0x%x", result))
      return nil
    }
    connection = conn
    return conn
  }

  // 关掉大写锁定。成功返回真。
  @discardableResult
  static func turnOff() -> Bool {
    guard let conn = connect() else { return false }
    let result = IOHIDSetModifierLockState(conn, Int32(kIOHIDCapsLockState), false)
    if result != KERN_SUCCESS {
      print(String(format: "NovaCapsLock: IOHIDSetModifierLockState failed 0x%x", result))
      // 连接可能失效了，下次重新开。
      IOServiceClose(conn)
      connection = 0
      return false
    }
    return true
  }
}
