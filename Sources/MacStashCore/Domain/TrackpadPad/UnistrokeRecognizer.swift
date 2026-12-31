import Foundation

public struct TrackpadGestureTemplate: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var symbolName: String
    public var action: TrackpadPadAction
    public var samples: [[TrackpadPoint]]
    public var isEnabled: Bool
    public var isBuiltIn: Bool
    public var isDirectionAgnostic: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        symbolName: String,
        action: TrackpadPadAction,
        samples: [[TrackpadPoint]],
        isEnabled: Bool = true,
        isBuiltIn: Bool = false,
        isDirectionAgnostic: Bool = false
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.action = action
        self.samples = samples
        self.isEnabled = isEnabled
        self.isBuiltIn = isBuiltIn
        self.isDirectionAgnostic = isDirectionAgnostic
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.name = try c.decode(String.self, forKey: .name)
        self.symbolName = try c.decode(String.self, forKey: .symbolName)
        self.action = try c.decode(TrackpadPadAction.self, forKey: .action)
        self.samples = try c.decode([[TrackpadPoint]].self, forKey: .samples)
        self.isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        self.isBuiltIn = try c.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        self.isDirectionAgnostic = try c.decodeIfPresent(Bool.self, forKey: .isDirectionAgnostic) ?? false
    }
}

/// Pre-vectorized gesture library so recognition avoids re-resampling template samples on every lift.
public struct PreparedGestureLibrary: Equatable, Sendable {
    fileprivate struct Entry: Equatable, Sendable {
        let template: TrackpadGestureTemplate
        let vectors: [[Double]]
    }

    fileprivate let entries: [Entry]

    public init(templates: [TrackpadGestureTemplate]) {
        self.entries = templates.compactMap { template in
            guard template.isEnabled, !template.samples.isEmpty else { return nil }
            var vectors: [[Double]] = []
            vectors.reserveCapacity(template.samples.count * (template.isDirectionAgnostic ? 2 : 1))
            for sample in template.samples where sample.count >= 2 {
                vectors.append(UnistrokeRecognizer.vectorize(sample))
                if template.isDirectionAgnostic {
                    vectors.append(UnistrokeRecognizer.vectorize(Array(sample.reversed())))
                }
            }
            guard !vectors.isEmpty else { return nil }
            return Entry(template: template, vectors: vectors)
        }
    }
}

public struct TrackpadGestureMatch: Equatable, Sendable {
    public let template: TrackpadGestureTemplate
    public let confidence: Double
    public let distance: Double
    public let runnerUpConfidence: Double

    public init(
        template: TrackpadGestureTemplate,
        confidence: Double,
        distance: Double,
        runnerUpConfidence: Double
    ) {
        self.template = template
        self.confidence = confidence
        self.distance = distance
        self.runnerUpConfidence = runnerUpConfidence
    }
}

/// Pure-Swift implementation of the `$1 Unistroke` + `Protractor` recognizer.
/// Fast (< 1ms per typical template library), orientation/scale/translation tolerant, zero allocations beyond small arrays.
public enum UnistrokeRecognizer {
    public static let resampleCount: Int = 64
    public static let squareSize: Double = 250.0

    public static func pathLength(_ points: [TrackpadPoint]) -> Double {
        guard points.count > 1 else { return 0.0 }
        var total = 0.0
        for idx in 1..<points.count {
            total += points[idx - 1].distance(to: points[idx])
        }
        return total
    }

    public static func boundingBoxDiagonal(_ points: [TrackpadPoint]) -> Double {
        guard let first = points.first else { return 0.0 }
        var minX = first.x
        var maxX = first.x
        var minY = first.y
        var maxY = first.y
        for p in points.dropFirst() {
            if p.x < minX { minX = p.x }
            if p.x > maxX { maxX = p.x }
            if p.y < minY { minY = p.y }
            if p.y > maxY { maxY = p.y }
        }
        let w = maxX - minX
        let h = maxY - minY
        return (w * w + h * h).squareRoot()
    }

    public static func centroid(_ points: [TrackpadPoint]) -> TrackpadPoint {
        guard !points.isEmpty else { return TrackpadPoint(x: 0, y: 0) }
        var sx = 0.0
        var sy = 0.0
        for p in points {
            sx += p.x
            sy += p.y
        }
        let inv = 1.0 / Double(points.count)
        return TrackpadPoint(x: sx * inv, y: sy * inv)
    }

    public static func indicativeAngle(_ points: [TrackpadPoint]) -> Double {
        guard let first = points.first else { return 0.0 }
        let c = centroid(points)
        return atan2(c.y - first.y, c.x - first.x)
    }

    public static func resample(_ input: [TrackpadPoint], count: Int = resampleCount) -> [TrackpadPoint] {
        guard count > 1, !input.isEmpty else { return input }
        if input.count == 1 {
            return Array(repeating: input[0], count: count)
        }
        var pts = input
        let totalLength = pathLength(pts)
        guard totalLength > 1e-6 else {
            return Array(repeating: pts[0], count: count)
        }

        let interval = totalLength / Double(count - 1)
        var accumulated = 0.0
        var result: [TrackpadPoint] = [pts[0]]
        var idx = 1

        while idx < pts.count {
            let prev = pts[idx - 1]
            let curr = pts[idx]
            let d = prev.distance(to: curr)
            if d > 1e-9 && (accumulated + d) >= interval {
                let t = (interval - accumulated) / d
                let q = TrackpadPoint(
                    x: prev.x + t * (curr.x - prev.x),
                    y: prev.y + t * (curr.y - prev.y)
                )
                result.append(q)
                pts.insert(q, at: idx)
                accumulated = 0.0
            } else {
                accumulated += d
            }
            idx += 1
        }

        if result.count < count, let last = pts.last {
            while result.count < count {
                result.append(last)
            }
        }
        if result.count > count {
            result = Array(result.prefix(count))
        }
        return result
    }

    public static func rotateBy(_ points: [TrackpadPoint], radians: Double) -> [TrackpadPoint] {
        let c = centroid(points)
        let cosA = cos(radians)
        let sinA = sin(radians)
        return points.map { p in
            let dx = p.x - c.x
            let dy = p.y - c.y
            return TrackpadPoint(
                x: dx * cosA - dy * sinA + c.x,
                y: dx * sinA + dy * cosA + c.y
            )
        }
    }

    public static func scaleToSquare(_ points: [TrackpadPoint], size: Double = squareSize) -> [TrackpadPoint] {
        guard let first = points.first else { return points }
        var minX = first.x
        var maxX = first.x
        var minY = first.y
        var maxY = first.y
        for p in points.dropFirst() {
            if p.x < minX { minX = p.x }
            if p.x > maxX { maxX = p.x }
            if p.y < minY { minY = p.y }
            if p.y > maxY { maxY = p.y }
        }
        let width = maxX - minX
        let height = maxY - minY
        // Uniform scale preserves aspect ratio so horizontal lines and narrow crescents don't distort into squares.
        let maxDim = max(width, height, 1e-6)
        let scale = size / maxDim
        return points.map { p in
            TrackpadPoint(
                x: (p.x - minX) * scale,
                y: (p.y - minY) * scale
            )
        }
    }

    public static func translateToOrigin(_ points: [TrackpadPoint]) -> [TrackpadPoint] {
        let c = centroid(points)
        return points.map { TrackpadPoint(x: $0.x - c.x, y: $0.y - c.y) }
    }

    /// Converts a raw stroke into an L2-normalized Protractor feature vector (`2 * resampleCount` elements).
    public static func vectorize(_ points: [TrackpadPoint]) -> [Double] {
        let resampled = resample(points, count: resampleCount)
        let angle = indicativeAngle(resampled)
        let rotated = rotateBy(resampled, radians: -angle)
        let scaled = scaleToSquare(rotated, size: squareSize)
        let centered = translateToOrigin(scaled)

        var vector: [Double] = []
        vector.reserveCapacity(centered.count * 2)
        var sumSq = 0.0
        for p in centered {
            vector.append(p.x)
            vector.append(p.y)
            sumSq += p.x * p.x + p.y * p.y
        }
        let magnitude = sumSq.squareRoot()
        guard magnitude > 1e-9 else { return vector }
        let inv = 1.0 / magnitude
        for idx in vector.indices {
            vector[idx] *= inv
        }
        return vector
    }

    /// Closed-form optimal cosine distance (Protractor) using `atan2` + `hypot` so 90-degree
    /// rotations (`a == 0, b != 0`) are computed accurately and `acos` never yields `NaN`.
    public static func optimalCosineDistance(v1: [Double], v2: [Double]) -> Double {
        let n = min(v1.count, v2.count)
        guard n >= 2 else { return .pi * 0.5 }
        var a = 0.0
        var b = 0.0
        var idx = 0
        while idx + 1 < n {
            a += v1[idx] * v2[idx] + v1[idx + 1] * v2[idx + 1]
            b += v1[idx] * v2[idx + 1] - v1[idx + 1] * v2[idx]
            idx += 2
        }
        if hypot(a, b) < 1e-9 {
            return .pi * 0.5
        }
        let maxAngle = Double.pi / 3.0
        let rawAngle = atan2(b, a)
        let angle = max(-maxAngle, min(maxAngle, rawAngle))
        let dot = max(-1.0, min(1.0, a * cos(angle) + b * sin(angle)))
        return acos(dot)
    }

    public static func confidence(fromCosineDistance distance: Double) -> Double {
        guard distance.isFinite else { return 0.0 }
        return max(0.0, min(1.0, 1.0 - distance / (.pi * 0.5)))
    }

    public static func isValidStroke(_ stroke: [TrackpadPoint]) -> Bool {
        guard stroke.count >= Defaults.TrackpadPad.minStrokePoints else { return false }
        guard pathLength(stroke) >= Defaults.TrackpadPad.minStrokePathLength else { return false }
        guard boundingBoxDiagonal(stroke) >= Defaults.TrackpadPad.minStrokeDiagonal else { return false }
        return stroke.allSatisfy(\.isFinite)
    }

    public static func recognize(
        stroke: [TrackpadPoint],
        prepared: PreparedGestureLibrary,
        minConfidence: Double = Defaults.TrackpadPad.defaultMinConfidence
    ) -> TrackpadGestureMatch? {
        guard isValidStroke(stroke) else { return nil }
        let candidateVec = vectorize(stroke)
        guard !candidateVec.isEmpty else { return nil }

        var bestTemplate: TrackpadGestureTemplate?
        var bestDistance = Double.greatestFiniteMagnitude
        var bestConfidence = 0.0
        var runnerUpConfidence = 0.0

        for entry in prepared.entries {
            var templateBestDist = Double.greatestFiniteMagnitude
            for sampleVec in entry.vectors {
                let dist = optimalCosineDistance(v1: sampleVec, v2: candidateVec)
                if dist < templateBestDist {
                    templateBestDist = dist
                }
            }
            let conf = confidence(fromCosineDistance: templateBestDist)
            if conf > bestConfidence {
                runnerUpConfidence = bestConfidence
                bestConfidence = conf
                bestDistance = templateBestDist
                bestTemplate = entry.template
            } else if conf > runnerUpConfidence {
                runnerUpConfidence = conf
            }
        }

        guard let matched = bestTemplate, bestConfidence >= minConfidence else {
            return nil
        }

        return TrackpadGestureMatch(
            template: matched,
            confidence: bestConfidence,
            distance: bestDistance,
            runnerUpConfidence: runnerUpConfidence
        )
    }

    public static func recognize(
        stroke: [TrackpadPoint],
        templates: [TrackpadGestureTemplate],
        minConfidence: Double = Defaults.TrackpadPad.defaultMinConfidence
    ) -> TrackpadGestureMatch? {
        recognize(stroke: stroke, prepared: PreparedGestureLibrary(templates: templates), minConfidence: minConfidence)
    }

    /// Computes minimum pairwise confidence across a gesture's recorded samples (1.0 if fewer than 2 samples).
    public static func sampleConsistency(samples: [[TrackpadPoint]]) -> Double {
        let valid = samples.filter { $0.count >= 2 }
        guard valid.count >= 2 else { return 1.0 }
        let vectors = valid.map { vectorize($0) }
        var minConf = 1.0
        for i in 0..<vectors.count {
            for j in (i + 1)..<vectors.count {
                let dist = optimalCosineDistance(v1: vectors[i], v2: vectors[j])
                let conf = confidence(fromCosineDistance: dist)
                if conf < minConf {
                    minConf = conf
                }
            }
        }
        return minConf
    }

    // MARK: - Built-in Default Templates

    public static func defaultTemplates() -> [TrackpadGestureTemplate] {
        [
            TrackpadGestureTemplate(
                id: UUID(uuidString: "11111111-1111-4111-8111-000000000001") ?? UUID(),
                name: "Crescent",
                symbolName: "moon.fill",
                action: .toggleDarkMode,
                samples: synthesizeVariations(makeCrescentSample()),
                isEnabled: true,
                isBuiltIn: true,
                isDirectionAgnostic: true
            ),
            TrackpadGestureTemplate(
                id: UUID(uuidString: "11111111-1111-4111-8111-000000000002") ?? UUID(),
                name: "Circle",
                symbolName: "circle",
                action: .toggleKeepAwake,
                samples: synthesizeVariations(makeCircleSample()),
                isEnabled: true,
                isBuiltIn: true,
                isDirectionAgnostic: true
            ),
            TrackpadGestureTemplate(
                id: UUID(uuidString: "11111111-1111-4111-8111-000000000003") ?? UUID(),
                name: "Checkmark",
                symbolName: "checkmark",
                action: .toggleMicMute,
                samples: synthesizeVariations(makeCheckmarkSample()),
                isEnabled: true,
                isBuiltIn: true
            ),
            TrackpadGestureTemplate(
                id: UUID(uuidString: "11111111-1111-4111-8111-000000000004") ?? UUID(),
                name: "Bolt",
                symbolName: "bolt.fill",
                action: .captureScreenshot,
                samples: synthesizeVariations(makeBoltSample()),
                isEnabled: true,
                isBuiltIn: true
            )
        ]
    }

    private static func synthesizeVariations(_ base: [TrackpadPoint]) -> [[TrackpadPoint]] {
        let slightlyWider = base.map { p in
            TrackpadPoint(x: 0.5 + (p.x - 0.5) * 1.08, y: 0.5 + (p.y - 0.5) * 0.96).clamped()
        }
        let slightlyRotated = rotateBy(base, radians: 0.12).map { $0.clamped() }
        return [base, slightlyWider, slightlyRotated]
    }

    private static func makeCrescentSample() -> [TrackpadPoint] {
        // C-shape arc matching the crescent moon gesture (top -> left -> bottom).
        var pts: [TrackpadPoint] = []
        let steps = 28
        for idx in 0...steps {
            let t = Double(idx) / Double(steps)
            let angle = (0.35 + t * 1.30) * .pi
            pts.append(TrackpadPoint(
                x: 0.55 + 0.24 * cos(angle),
                y: 0.50 + 0.28 * sin(angle)
            ))
        }
        return pts
    }

    private static func makeCircleSample() -> [TrackpadPoint] {
        var pts: [TrackpadPoint] = []
        let steps = 32
        for idx in 0...steps {
            let angle = (Double(idx) / Double(steps)) * (2.0 * .pi)
            pts.append(TrackpadPoint(
                x: 0.50 + 0.22 * cos(angle),
                y: 0.50 + 0.22 * sin(angle)
            ))
        }
        return pts
    }

    private static func makeCheckmarkSample() -> [TrackpadPoint] {
        let p0 = TrackpadPoint(x: 0.26, y: 0.50)
        let p1 = TrackpadPoint(x: 0.43, y: 0.30)
        let p2 = TrackpadPoint(x: 0.74, y: 0.70)
        return interpolatePolyline([p0, p1, p2], segmentsPerEdge: 12)
    }

    private static func makeBoltSample() -> [TrackpadPoint] {
        let p0 = TrackpadPoint(x: 0.28, y: 0.72)
        let p1 = TrackpadPoint(x: 0.70, y: 0.72)
        let p2 = TrackpadPoint(x: 0.30, y: 0.30)
        let p3 = TrackpadPoint(x: 0.72, y: 0.30)
        return interpolatePolyline([p0, p1, p2, p3], segmentsPerEdge: 10)
    }

    private static func interpolatePolyline(_ vertices: [TrackpadPoint], segmentsPerEdge: Int) -> [TrackpadPoint] {
        guard vertices.count >= 2 else { return vertices }
        var out: [TrackpadPoint] = []
        for idx in 0..<(vertices.count - 1) {
            let a = vertices[idx]
            let b = vertices[idx + 1]
            let end = (idx == vertices.count - 2) ? segmentsPerEdge : (segmentsPerEdge - 1)
            for s in 0...end {
                let t = Double(s) / Double(segmentsPerEdge)
                out.append(TrackpadPoint(
                    x: a.x + (b.x - a.x) * t,
                    y: a.y + (b.y - a.y) * t
                ))
            }
        }
        return out
    }
}
