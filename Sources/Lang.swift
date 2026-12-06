// 界面语言：系统首选语言是中文时显示中文，其他一律英文
import Foundation

let isChinese: Bool = Locale.preferredLanguages.first?.hasPrefix("zh") ?? false

/// 同一句话的中英文；按系统语言挑一个
@inline(__always) func L(_ zh: String, _ en: String) -> String { isChinese ? zh : en }
