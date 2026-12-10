# Use the Xcode toolchain when Xcode is installed. The Command Line Tools give linker warnings
# about search paths that they do not have.
export DEVELOPER_DIR := env("DEVELOPER_DIR", if path_exists("/Applications/Xcode.app") == "true" { "/Applications/Xcode.app/Contents/Developer" } else { `xcode-select -p` })

# Show the recipes.
default:
    @just --list

# Build the package. A compiler warning stops the build.
build:
    swift build -Xswiftc -warnings-as-errors

# Run the tests.
test:
    swift test -Xswiftc -warnings-as-errors

# Check the format of the Swift code and the shell scripts.
lint:
    swift format lint --strict --recursive Package.swift Sources Tests art
    shellcheck scripts/*.sh
    shfmt --diff scripts

# Format the Swift code and the shell scripts.
format:
    swift format format --in-place --recursive Package.swift Sources Tests art
    shfmt --write scripts

# Build build/Voiceover.app.
app:
    scripts/build-app.sh

# Build and open the app, for example: just run demo.mp4 cues.tsv
run *files: app
    open -a build/Voiceover.app {{ files }}

# Draw the app icon and the website images with art/scene.swift.
art:
    mkdir -p build site/assets
    xcrun swiftc -O -swift-version 6 -warnings-as-errors art/scene.swift -o build/scene
    build/scene icon App/AppIcon.icon/Assets/scene.png
    build/scene tile site/assets/icon-512.png 512
    build/scene tile site/assets/favicon-64.png 64
    build/scene icon build/icon-1024.png
    sips -Z 180 build/icon-1024.png --out site/assets/apple-touch-icon.png >/dev/null
    build/scene wide build/hero.png 2400 1200
    sips -s format jpeg -s formatOptions 82 build/hero.png --out site/assets/hero-2400.jpg >/dev/null
    sips -s format jpeg -s formatOptions 82 -Z 1200 build/hero.png --out site/assets/hero-1200.jpg >/dev/null
    build/scene wide build/og.png 1200 630
    sips -s format jpeg -s formatOptions 85 build/og.png --out site/assets/og.jpg >/dev/null
