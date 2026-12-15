SHELL := /bin/sh
BUILD := .build
APP := $(BUILD)/Onyx Atlas.app
CORE := Atlas/AtlasCalendar.swift Atlas/AtlasAgenda.swift
VIEW := $(CORE) Atlas/AtlasView.swift
FLAGS := -parse-as-library -warnings-as-errors

.PHONY: build run test preview

build:
	mkdir -p "$(APP)/Contents/MacOS"
	cp Info.plist "$(APP)/Contents/Info.plist"
	swiftc $(FLAGS) $(VIEW) OnyxAtlas.swift -o "$(APP)/Contents/MacOS/OnyxAtlas"
	codesign --force --sign - "$(APP)"
	codesign --verify --strict "$(APP)"

run: build
	open "$(APP)"

test:
	mkdir -p $(BUILD)
	swiftc $(FLAGS) $(CORE) Tests/AtlasTests.swift -o $(BUILD)/atlas-tests
	$(BUILD)/atlas-tests
	swiftc $(FLAGS) RunJournal.swift RunJournalTests.swift -o $(BUILD)/journal-tests
	$(BUILD)/journal-tests

preview:
	mkdir -p $(BUILD)
	swiftc $(FLAGS) $(VIEW) Tests/Preview.swift -o $(BUILD)/preview
	$(BUILD)/preview $(BUILD)
