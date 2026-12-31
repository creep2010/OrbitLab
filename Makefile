CXX = clang++
CXXFLAGS = -std=c++17 -Wall -Wextra -O2
.PHONY: run test clean
run: app
	open build/OrbitLab2.app
build/OrbitLab: src/main.mm src/physics.cpp src/physics.hpp
	mkdir -p build
	$(CXX) $(CXXFLAGS) -fobjc-arc src/main.mm src/physics.cpp -framework Cocoa -o $@
test:
	mkdir -p build
	$(CXX) $(CXXFLAGS) tests/test.cpp src/physics.cpp -o build/tests
	./build/tests
clean:
	rm -rf build

.PHONY: app
app: build/OrbitLab Info.plist
	mkdir -p build/OrbitLab2.app/Contents/MacOS
	cp Info.plist build/OrbitLab2.app/Contents/
	cp build/OrbitLab build/OrbitLab2.app/Contents/MacOS/
	codesign --force --sign - build/OrbitLab2.app
