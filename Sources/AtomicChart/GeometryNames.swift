// Without Core Graphics, Foundation has rectangles of its own, with the same names as the ones of AtomicUI.
#if !canImport(CoreGraphics)
import AtomicUI

public typealias CGFloat = AtomicUI.CGFloat
public typealias CGPoint = AtomicUI.CGPoint
public typealias CGRect = AtomicUI.CGRect
public typealias CGSize = AtomicUI.CGSize
#endif
