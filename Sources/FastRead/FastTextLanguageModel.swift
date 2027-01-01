import Foundation

/// fastText lid.176 evidence source (ported from the proven Windows
/// spike, Manh 2026-12-15): pure Swift inference of the quantized
/// model, no external library. Weights are CC BY-SA 3.0 and never
/// bundled — downloaded on demand like OCR data; without the model
/// the segmenter falls back to hand-written evidence alone. This is
/// one capped evidence source inside sequence scoring, never a
/// replacement: script/diacritic evidence still overrides known
/// fastText reverse errors.
final class FastTextLanguageModel: @unchecked Sendable {
    // Evidence shaping constants, same as Windows.
    private static let evidenceScale = 0.55
    private static let evidenceCap = 2.5

    private let dim: Int
    private let bucket: Int
    private let minn: Int
    private let maxn: Int
    private let nwords: Int
    private let wordIDs: [String: Int]
    private let pruneIndex: [Int: Int]
    private let codes: [UInt8]
    private let centroids: [Float]
    private let normCodes: [UInt8]
    private let normCentroids: [Float]
    private let output: [Float]
    private let labels: [String]
    private let parent: [Int]
    private let binary: [Bool]

    // Store the parsed model tables.
    private init(
        dim: Int, bucket: Int, minn: Int, maxn: Int, nwords: Int,
        wordIDs: [String: Int], pruneIndex: [Int: Int],
        codes: [UInt8], centroids: [Float], normCodes: [UInt8],
        normCentroids: [Float], output: [Float], labels: [String],
        parent: [Int], binary: [Bool]
    ) {
        self.dim = dim
        self.bucket = bucket
        self.minn = minn
        self.maxn = maxn
        self.nwords = nwords
        self.wordIDs = wordIDs
        self.pruneIndex = pruneIndex
        self.codes = codes
        self.centroids = centroids
        self.normCodes = normCodes
        self.normCentroids = normCentroids
        self.output = output
        self.labels = labels
        self.parent = parent
        self.binary = binary
    }

    // Parse a quantized lid.176.ftz file; nil on a bad file.
    static func load(from url: URL) -> FastTextLanguageModel? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        var reader = Reader(data: data)
        guard let model = parse(&reader) else { return nil }
        return model
    }

    // Parse the model binary layout.
    private static func parse(_ reader: inout Reader) -> FastTextLanguageModel? {
        // Header: magic, version, args, sampling threshold.
        guard reader.int32() != nil, reader.int32() != nil,
              let dim = reader.int32() else { return nil }
        for _ in 0..<7 { guard reader.int32() != nil else { return nil } }
        guard let bucket = reader.int32(),
              let minn = reader.int32(),
              let maxn = reader.int32(),
              reader.int32() != nil,
              reader.double() != nil else { return nil }

        // Dictionary: words first, then __label__ entries.
        guard let size = reader.int32(),
              let nwords = reader.int32(),
              reader.int32() != nil,
              reader.int64() != nil,
              let pruneCount = reader.int64() else { return nil }
        var wordIDs: [String: Int] = [:]
        var labels: [String] = []
        var labelCounts: [Int64] = []
        for _ in 0..<size {
            guard let word = reader.nullTerminated(),
                  let count = reader.int64(),
                  let type = reader.byte() else { return nil }
            if type == 1 {
                labels.append(word.replacingOccurrences(of: "__label__", with: ""))
                labelCounts.append(count)
            } else {
                wordIDs[word] = wordIDs.count
            }
        }
        // Pruned subword buckets: bucket id to row offset.
        var pruneIndex: [Int: Int] = [:]
        for _ in 0..<pruneCount {
            guard let key = reader.int32(),
                  let value = reader.int32() else { return nil }
            pruneIndex[Int(key)] = Int(value)
        }

        // Quantized input matrix.
        guard reader.byte() != nil, reader.byte() != nil,
              let rows = reader.int64(),
              reader.int64() != nil,
              let codesSize = reader.int32(),
              let codes = reader.bytes(Int(codesSize)),
              reader.int32() != nil,
              reader.int32() != nil,
              reader.int32() != nil,
              reader.int32() != nil,
              let centroids = reader.floats(256 * Int(dim)),
              let normCodes = reader.bytes(Int(rows)),
              reader.int32() != nil,
              reader.int32() != nil,
              reader.int32() != nil,
              reader.int32() != nil,
              let normCentroids = reader.floats(256),
              reader.byte() != nil else { return nil }

        // Dense output matrix over tree internal nodes.
        guard let outRows = reader.int64(),
              reader.int64() != nil,
              let output = reader.floats(Int(outRows) * Int(dim))
        else { return nil }

        // Huffman tree over label counts.
        let (parent, binary) = buildTree(counts: labelCounts)
        return FastTextLanguageModel(
            dim: Int(dim), bucket: Int(bucket), minn: Int(minn),
            maxn: Int(maxn), nwords: Int(nwords), wordIDs: wordIDs,
            pruneIndex: pruneIndex, codes: codes, centroids: centroids,
            normCodes: normCodes, normCentroids: normCentroids,
            output: output, labels: labels, parent: parent, binary: binary
        )
    }

    // Capped, centred evidence per candidate language for one word.
    func evidence(word: String, candidates: Set<String>) -> [String: Double] {
        var logProbs: [String: Double] = [:]
        for language in candidates {
            if let value = logProbability(word: word, language: language) {
                logProbs[language] = value
            }
        }
        guard logProbs.count >= 2 else { return [:] }
        let mean = logProbs.values.reduce(0, +) / Double(logProbs.count)
        // Short-word damping, same as Windows log #421/#425 tuning.
        let letters = word.filter(\.isLetter).count
        let factor = WordEvidenceScorer.isVietnameseSyllableShape(word)
            ? 0.1
            : letters <= 2 ? 0.4 : 1.0
        return logProbs.mapValues {
            min(max(($0 - mean) * Self.evidenceScale * factor,
                    -Self.evidenceCap), Self.evidenceCap)
        }
    }

    // Log-probability of one language for one word.
    func logProbability(word: String, language: String) -> Double? {
        let labelName = Self.labelName(for: language)
        guard let label = labels.firstIndex(of: labelName) else { return nil }
        let hidden = hiddenVector(word: word)
        var node = label
        var logProb = 0.0
        // Walk leaf to root, sigmoid per tree decision.
        while parent[node] >= 0 {
            let parentNode = parent[node]
            let row = parentNode - labels.count
            var dot = 0.0
            for j in 0..<dim {
                dot += hidden[j] * Double(output[row * dim + j])
            }
            let signed = binary[node] ? dot : -dot
            logProb -= log(1 + exp(-signed))
            node = parentNode
        }
        return logProb
    }

    // Map a normalized candidate code to a fastText label.
    private static func labelName(for language: String) -> String {
        switch language {
        case "zh-Hans", "zh-Hant": return "zh"
        case "pt-BR": return "pt"
        case "nb": return "no"
        case "fil": return "tl"
        default: return language
        }
    }

    // Averaged input vectors of the word's kept subwords + </s>.
    private func hiddenVector(word: String) -> [Double] {
        var hidden = [Double](repeating: 0, count: dim)
        var count = 0
        for row in subwordRows(word: word) {
            count += 1
            let norm = Double(normCentroids[Int(normCodes[row])])
            let nsubq = dim / 2
            for sub in 0..<nsubq {
                let code = Int(codes[row * nsubq + sub])
                for j in 0..<2 {
                    hidden[sub * 2 + j] +=
                        Double(centroids[(sub * 256 + code) * 2 + j]) * norm
                }
            }
        }
        if count > 0 {
            for j in 0..<dim { hidden[j] /= Double(count) }
        }
        return hidden
    }

    // Input-matrix rows for a word plus the </s> row.
    private func subwordRows(word: String) -> [Int] {
        var rows: [Int] = []
        if let id = wordIDs[word] { rows.append(id) }
        let bytes = [UInt8]("<\(word)>".utf8)
        // UTF-8 character start offsets.
        var starts: [Int] = []
        for i in bytes.indices where bytes[i] & 0xC0 != 0x80 {
            starts.append(i)
        }
        starts.append(bytes.count)
        for n in minn...maxn where n < starts.count {
            for i in 0..<(starts.count - n) {
                let start = starts[i]
                let length = starts[i + n] - start
                if length == bytes.count { continue }
                let hash = Self.hash(bytes: bytes, start: start, length: length)
                if let offset = pruneIndex[Int(hash % UInt32(bucket))] {
                    rows.append(nwords + offset)
                }
            }
        }
        if let eos = wordIDs["</s>"] { rows.append(eos) }
        return rows
    }

    // fastText FNV-1a hash over signed bytes.
    private static func hash(bytes: [UInt8], start: Int, length: Int) -> UInt32 {
        var hash: UInt32 = 2_166_136_261
        for i in start..<(start + length) {
            hash ^= UInt32(bitPattern: Int32(Int8(bitPattern: bytes[i])))
            hash &*= 16_777_619
        }
        return hash
    }

    // Huffman tree: parent + right-child flag per node.
    private static func buildTree(counts: [Int64]) -> ([Int], [Bool]) {
        let total = counts.count * 2 - 1
        var parent = [Int](repeating: -1, count: total)
        var binary = [Bool](repeating: false, count: total)
        var nodeCounts = counts
        var heap = counts.enumerated().map { (count: $0.element, id: $0.offset) }
        // Pop the smallest (count, id) pair.
        func popMin() -> Int {
            var best = 0
            for i in heap.indices
            where (heap[i].count, heap[i].id) < (heap[best].count, heap[best].id) {
                best = i
            }
            return heap.remove(at: best).id
        }
        for i in 0..<(counts.count - 1) {
            let a = popMin()
            let b = popMin()
            let node = counts.count + i
            parent[a] = node
            binary[a] = false
            parent[b] = node
            binary[b] = true
            nodeCounts.append(nodeCounts[a] + nodeCounts[b])
            heap.append((count: nodeCounts[node], id: node))
        }
        return (parent, binary)
    }

    // Little-endian binary reader over the model file.
    private struct Reader {
        let data: Data
        var offset = 0

        // Read raw bytes.
        mutating func bytes(_ count: Int) -> [UInt8]? {
            guard count >= 0, offset + count <= data.count else { return nil }
            defer { offset += count }
            return [UInt8](data[offset..<(offset + count)])
        }

        // Read one byte.
        mutating func byte() -> UInt8? { bytes(1)?.first }

        // Read a little-endian Int32.
        mutating func int32() -> Int32? {
            guard let raw = bytes(4) else { return nil }
            return raw.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        }

        // Read a little-endian Int64.
        mutating func int64() -> Int64? {
            guard let raw = bytes(8) else { return nil }
            return raw.withUnsafeBytes { $0.loadUnaligned(as: Int64.self) }
        }

        // Read a little-endian Double.
        mutating func double() -> Double? {
            guard let raw = bytes(8) else { return nil }
            return raw.withUnsafeBytes { $0.loadUnaligned(as: Double.self) }
        }

        // Read little-endian Float values.
        mutating func floats(_ count: Int) -> [Float]? {
            guard let raw = bytes(count * 4) else { return nil }
            return raw.withUnsafeBytes { buffer in
                (0..<count).map {
                    buffer.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self)
                }
            }
        }

        // Read a null-terminated UTF-8 string.
        mutating func nullTerminated() -> String? {
            var raw: [UInt8] = []
            while let byte = byte() {
                if byte == 0 { return String(bytes: raw, encoding: .utf8) }
                raw.append(byte)
            }
            return nil
        }
    }
}
