import Foundation

/// 面包屑日志：写入宿主 App 的 tmp 目录，方便排查注入后的崩溃点
func SHXLog(_ message: String) {
    NSLog("[ShellXWeChat] %@", message)

    let line = "[\(Date())] \(message)\n"
    let path = NSTemporaryDirectory() + "shellx-wechat.log"

    if FileManager.default.fileExists(atPath: path),
       let handle = FileHandle(forWritingAtPath: path) {
        handle.seekToEndOfFile()
        if let data = line.data(using: .utf8) {
            handle.write(data)
        }
        handle.closeFile()
    } else {
        try? line.write(toFile: path, atomically: true, encoding: .utf8)
    }
}
