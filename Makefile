.PHONY: build install run uninstall clean icon release

build:
	./scripts/build-app.sh

install: build
	-pkill -x Garland
	rm -rf /Applications/Garland.app
	ditto build/Garland.app /Applications/Garland.app
	open /Applications/Garland.app

run: build
	-pkill -x Garland
	open build/Garland.app

uninstall:
	-pkill -x Garland
	rm -rf /Applications/Garland.app

clean:
	rm -rf .build build

icon:
	./scripts/make-icon.sh

release:
	./scripts/release.sh
