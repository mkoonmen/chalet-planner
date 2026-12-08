import Foundation

// The model code (rules, fit check, rearrange) also builds on Linux, where the fast test run lives (ci/model.sh).
// Apple's simd module isn't there, so these are the few functions the model uses.
#if !canImport(simd)
func simd_length(_ v: SIMD2<Double>) -> Double { (v.x * v.x + v.y * v.y).squareRoot() }
func simd_dot(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double { a.x * b.x + a.y * b.y }
func simd_distance(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double { simd_length(a - b) }
#endif
