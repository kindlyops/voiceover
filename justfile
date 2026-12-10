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
    swift format lint --strict --recursive Package.swift Sources Tests
    shellcheck scripts/*.sh
    shfmt --diff scripts

# Format the Swift code and the shell scripts.
format:
    swift format format --in-place --recursive Package.swift Sources Tests
    shfmt --write scripts

# Build build/Voiceover.app.
app:
    scripts/build-app.sh

# Build and open the app, for example: just run demo.mp4 cues.tsv
run *files: app
    open -a build/Voiceover.app {{ files }}
