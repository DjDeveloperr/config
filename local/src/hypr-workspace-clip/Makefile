CXX := g++
CXXFLAGS := -shared -fPIC -fno-gnu-unique -O3 -std=c++23 -Wall -Wextra -Wno-unused-parameter -DWLR_USE_UNSTABLE $(shell pkg-config --cflags hyprland)

TARGET := hypr_workspace_clip.so
INSTALL_DIR := $(HOME)/.local/lib/hypr-workspace-clip

all: $(TARGET)

$(TARGET): hypr_workspace_clip.cpp
	$(CXX) $(CXXFLAGS) -o $@ $<

install: $(TARGET)
	install -Dm755 $(TARGET) $(INSTALL_DIR)/$(TARGET)

clean:
	rm -f $(TARGET)

.PHONY: all install clean
