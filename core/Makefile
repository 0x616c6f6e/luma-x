.PHONY: test ios-xcframework clean

OUTPUT_DIR := ../ios/Frameworks
XCFRAMEWORK := $(OUTPUT_DIR)/MihomoCore.xcframework

test:
	go test ./...

# Run on macOS (local or GitHub Actions macos-latest) with gomobile installed:
#   go install golang.org/x/mobile/cmd/gomobile@latest && gomobile init
ios-xcframework:
	mkdir -p $(OUTPUT_DIR)
	gomobile bind -v -target=ios -o $(XCFRAMEWORK) -ldflags="-s -w" .

clean:
	rm -rf $(XCFRAMEWORK)
