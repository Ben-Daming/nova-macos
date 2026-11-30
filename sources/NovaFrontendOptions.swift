//
//  NovaFrontendOptions.swift
//  Squirrel
//
//  设置面板「选项」里由前端自己处理、不是 Rime 选项的开关，都默认关：
//  - 内嵌候选（nova-macos#26）：首选直接显示在输入框里，代替全角空格占位。等于 squirrel.yaml / nova.schema.yaml
//    的 style/inline_candidate，面板里没动过时照旧按 yaml，动过以后按面板。切换马上生效，不用重新加载设置。
//  - 大写锁定时单按 Shift 关大写、切中文（nova-macos#27，NovaCapsShift.swift）。
//  都记在 UserDefaults，和 NovaOptions 其他选择一样。
//

import AppKit
import SwiftUI

extension NovaOptions {
  private static let inlineCandidateKey = "NovaInlineCandidate"
  private static let capsShiftKey = "NovaCapsShiftToChinese"

  // nil：面板里没设过，按 yaml 的 style/inline_candidate。
  static var inlineCandidate: Bool? {
    get { UserDefaults.standard.object(forKey: inlineCandidateKey) == nil ? nil : UserDefaults.standard.bool(forKey: inlineCandidateKey) }
    set {
      UserDefaults.standard.set(newValue, forKey: inlineCandidateKey)
      NotificationCenter.default.post(name: changed, object: nil)
    }
  }

  static var capsShiftToChinese: Bool {
    get { UserDefaults.standard.bool(forKey: capsShiftKey) }
    set { UserDefaults.standard.set(newValue, forKey: capsShiftKey) }
  }
}

struct NovaFrontendSection: View {
  @State private var inlineCandidate = NovaOptions.inlineCandidate
    ?? (NSApp.squirrelAppDelegate.panel?.inlineCandidate ?? false)
  @State private var capsShift = NovaOptions.capsShiftToChinese

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("输入框与按键").font(.headline)
      Toggle("内嵌候选：首选直接显示在输入框里（代替全角空格占位）", isOn: Binding(
        get: { inlineCandidate },
        set: {
          inlineCandidate = $0
          NovaOptions.inlineCandidate = $0
        }))
      Toggle("大写锁定时单按 Shift：关掉大写锁定，切回中文", isOn: Binding(
        get: { capsShift },
        set: {
          capsShift = $0
          NovaOptions.capsShiftToChinese = $0
        }))
    }
  }
}
