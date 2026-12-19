.PHONY: run test bench build analyze clean

run:
	dart run bin/hexwild.dart

demo:
	dart run bin/hexwild.dart --demo

test:
	dart test

analyze:
	dart analyze

bench:
	dart run bench/bench.dart

build:
	mkdir -p dist
	dart compile exe bin/hexwild.dart -o dist/hexwild

clean:
	rm -rf .dart_tool build dist saves
