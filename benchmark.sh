#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
cat >build/Benchmark.swift <<'SWIFT'
import Foundation
import Metal
@main struct Benchmark {
    static func main() throws {
        print(Engine.device?.name ?? "Default Core Image")
        for file in CommandLine.arguments.dropFirst() {
            let photo = try Photo.read(URL(fileURLWithPath:file))
            let layers = try Engine.prepare(photo,Recipe(mode:.restore,useAI:false))
            let preview = try Engine.previewLayers(layers)
            for inputs in [preview,layers] {
                var samples = [Double]()
                for i in 0...20 {
                    let start = ProcessInfo.processInfo.systemUptime
                    try autoreleasepool {
                        let output = try Engine.blend(inputs,strength:Double(i*5),color:0)
                        guard output.dataProvider?.data != nil else { throw Problem("No output") }
                    }
                    if i > 0 { samples.append(1000*(ProcessInfo.processInfo.systemUptime-start)) }
                }
                samples.sort()
                print("\(inputs.original.width) × \(inputs.original.height) median \((samples[9]+samples[10])/2) ms")
            }
        }
    }
}
SWIFT
swiftc -O -D SWIFT_PACKAGE -parse-as-library Sources/{PhotoModels,Imaging}.swift build/Benchmark.swift -o build/Benchmark
build/Benchmark Resources/opt_family_before.jpg "$@"
