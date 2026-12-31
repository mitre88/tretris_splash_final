import CoreGraphics
#if canImport(UIKit)
import UIKit
typealias PlatformColor = UIColor
func platformColor(_ color: CGColor) -> UIColor { UIColor(cgColor: color) }
#else
import AppKit
typealias PlatformColor = NSColor
func platformColor(_ color: CGColor) -> NSColor { NSColor(cgColor: color) ?? .white }
#endif
