// swift-tools-version: 5.9
import PackageDescription
let package = Package(name:"Restore",platforms:[.macOS(.v13)],targets:[
    .executableTarget(name:"Restore",path:"Sources"),
    .testTarget(name:"RestoreTests",dependencies:["Restore"],path:"Tests",exclude:["PreviewHarness.txt"])
])
