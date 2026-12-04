#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d "${TMPDIR:-/tmp}/MergeExportChecks.XXXXXX")"
trap 'rm -rf "$check_dir"' EXIT
mkdir -p "$check_dir/Sources/Checks"
cp "$project_dir/MergePrototype/MeshBoolean.swift" "$project_dir/MergePrototype/VolumeUnion.swift" "$project_dir/MergePrototype/RealityMeshBridge.swift" "$check_dir/Sources/Checks/"
cp "$project_dir/MergePrototype/InsideGeometry.swift" "$project_dir/MergePrototype/StudioViewMode.swift" "$project_dir/MergePrototype/AppModel.swift" "$project_dir/MergePrototype/StudioTutorial.swift" "$check_dir/Sources/Checks/"
cp "$project_dir/MergePrototype/InteractionSession.swift" "$project_dir/MergePrototype/StudioExport.swift" "$check_dir/Sources/Checks/"
cp "$project_dir/Tests/StudioExportChecks.swift" "$check_dir/Sources/Checks/Checks.swift"
cat > "$check_dir/Package.swift" <<'SWIFT'
// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "MergeChecks", platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/nicklockwood/Euclid.git", exact: "0.10.8")],
    targets: [.executableTarget(name: "Checks", dependencies: [.product(name: "Euclid", package: "euclid")])])
SWIFT
MERGE_ASSET_DIRECTORY="$project_dir/MergePrototype/Resources" swift run --package-path "$check_dir" -c release Checks
