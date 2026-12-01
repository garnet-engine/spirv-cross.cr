# The C API exposes the GLSL, HLSL, MSL and JSON reflection backends.
DEFINES = -DSPIRV_CROSS_C_API_GLSL=1 -DSPIRV_CROSS_C_API_HLSL=1 -DSPIRV_CROSS_C_API_MSL=1 -DSPIRV_CROSS_C_API_REFLECT=1
SOURCES = $(wildcard vendor/*.cpp)
HEADERS = $(wildcard vendor/*.hpp vendor/*.h)
ifeq ($(OS),Windows_NT)
# Crystal on Windows links with MSVC's link.exe and the dynamic CRT, so build
# with cl.exe (from a Developer Command Prompt or vcvars). Options use the
# dash form so MSYS make does not rewrite them as paths.
OBJECTS = $(SOURCES:.cpp=.obj)
all: spirv-cross.lib
spirv-cross.lib: $(OBJECTS)
	lib -nologo -OUT:$@ $^
%.obj: %.cpp $(HEADERS)
	cl -nologo -O2 -std:c++17 -EHsc -MD $(DEFINES) -Ivendor -c $< -Fo$@
clean:
	rm -f $(OBJECTS) spirv-cross.lib
else
CXX ?= c++
CXXFLAGS ?= -O2 -std=c++17 -fPIC
AR ?= ar
OBJECTS = $(SOURCES:.cpp=.o)
all: libspirv-cross.a
libspirv-cross.a: $(OBJECTS)
	$(AR) rcs $@ $^
%.o: %.cpp $(HEADERS)
	$(CXX) $(CXXFLAGS) $(DEFINES) -Ivendor -c $< -o $@
clean:
	rm -f $(OBJECTS) libspirv-cross.a
endif
.PHONY: all clean
