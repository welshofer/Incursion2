import RealityKit

/// Explicit geometry budgets for small battlefield props; preserves beveled silhouettes.
@MainActor
enum BattlefieldMeshFactory {
    static func box(size: SIMD3<Float>, bevel: Float) -> MeshResource {
        let h = size / 2
        let r = min(bevel, min(h.x, min(h.y, h.z)) * 0.6)
        guard r > 0 else { return .generateBox(size: size) }
        let inner = h - SIMD3(repeating: r)
        var vertices: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], indices: [UInt32] = []
        func polygon(_ points: [SIMD3<Float>], normal: SIMD3<Float>) {
            var p = points
            if simd_dot(simd_cross(p[1]-p[0], p[2]-p[0]), normal) < 0 { p.reverse() }
            let base = UInt32(vertices.count)
            vertices += p; normals += Array(repeating: simd_normalize(normal), count: p.count)
            for i in 1..<(p.count-1) { indices += [base, base+UInt32(i), base+UInt32(i+1)] }
        }
        for axis in 0..<3 {
            let j = (axis+1)%3, k = (axis+2)%3
            for sign: Float in [-1, 1] {
                var normal = SIMD3<Float>.zero; normal[axis] = sign
                var points: [SIMD3<Float>] = []
                for (a,b): (Float,Float) in [(-1,-1),(1,-1),(1,1),(-1,1)] {
                    var p = SIMD3<Float>.zero
                    p[axis] = h[axis]*sign; p[j] = inner[j]*a; p[k] = inner[k]*b
                    points.append(p)
                }
                polygon(points, normal: normal)
            }
            for sj: Float in [-1,1] { for sk: Float in [-1,1] {
                var points: [SIMD3<Float>] = []
                for (end, side): (Float,Int) in [(-1,0),(1,0),(1,1),(-1,1)] {
                    var p = SIMD3<Float>.zero; p[axis] = inner[axis]*end
                    p[j] = (side == 0 ? h[j] : inner[j])*sj
                    p[k] = (side == 0 ? inner[k] : h[k])*sk
                    points.append(p)
                }
                var n = SIMD3<Float>.zero; n[j] = sj; n[k] = sk
                polygon(points, normal: n)
            } }
        }
        for x: Float in [-1,1] { for y: Float in [-1,1] { for z: Float in [-1,1] {
            let sign = SIMD3<Float>(x,y,z)
            var points: [SIMD3<Float>] = []
            for axis in 0..<3 { var p = inner; p[axis] = h[axis]; points.append(p*sign) }
            polygon(points, normal: sign)
        } } }
        var d = MeshDescriptor(name: "bounded-beveled-box")
        d.positions = .init(vertices); d.normals = .init(normals); d.primitives = .triangles(indices)
        return try! MeshResource.generate(from: [d])
    }

    static func sphere(radius: Float) -> MeshResource {
        let rings = 12, slices = 16
        var vertices: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], indices: [UInt32] = []
        for y in 0...rings { for x in 0...slices {
            let phi = Float(y) / Float(rings) * .pi, theta = Float(x) / Float(slices) * .pi * 2
            let n = SIMD3<Float>(sin(phi)*cos(theta), cos(phi), sin(phi)*sin(theta))
            normals.append(n); vertices.append(n*radius)
        } }
        for y in 0..<rings { for x in 0..<slices {
            let a = UInt32(y*(slices+1)+x), b = a+UInt32(slices+1)
            if y > 0 { indices += [a,a+1,b] }
            if y < rings-1 { indices += [a+1,b+1,b] }
        } }
        var d = MeshDescriptor(name: "bounded-sphere")
        d.positions = .init(vertices); d.normals = .init(normals); d.primitives = .triangles(indices)
        return try! MeshResource.generate(from: [d])
    }
}
