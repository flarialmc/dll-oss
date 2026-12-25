#include "ChunkBorder.hpp"


#include "Events/Render/Render3DEvent.hpp"
#include <Utils/Render/DrawUtil3D.hpp>
#include "Utils/Render/MaterialUtils.hpp"
#include <cmath>

void ChunkBorder::onEnable() {
    Listen(this, KeyEvent, &ChunkBorder::onKey)
    Listen(this, Render3DEvent, &ChunkBorder::onRender3D)
    Module::onEnable();
}

void ChunkBorder::onDisable() {
    Deafen(this, KeyEvent, &ChunkBorder::onKey)
    Deafen(this, Render3DEvent, &ChunkBorder::onRender3D)
    Module::onDisable();
}

void ChunkBorder::defaultConfig() {
    getKeybind();

    Module::defaultConfig("core");
    setDef("corner", (std::string) "0000ff", 1.f, false);
    setDef("mid", (std::string) "ffff00", 1.f, false);
    setDef("adj", (std::string) "ff0000", 1.f, false);
    setDef("horizLineSpacing", 2);
    setDef("vertLineSpacing", 2.f);

    setDef("toggle", false);
}

void ChunkBorder::settingsRender(float settingsOffset) {
    initSettingsPage();

    addToggle("Toggle (Java-like behaviour)", "", "toggle");
    addKeybind("Keybind", "", "keybind", true);
    extraPadding();

    addHeader("Chunk Border");
    addSliderInt("Horizontal Line Spacing", "", "horizLineSpacing", chunkSize, 1);
    addSlider("Vertical Line Spacing", "", "vertLineSpacing", 20.f, 1.f);

    addHeader("Line Colors");
    addColorPicker("Main Line Color", "", "mid");
    addColorPicker("Adjacent Chunks Line Color", "", "adj");
    addColorPicker("Corner Line Color", "", "corner");

    FlarialGUI::UnsetScrollView();

    resetPadding();
}

void ChunkBorder::onKey(KeyEvent &event) {
    if (!this->isEnabled()) return;
    if (this->isKeyPartOfKeybind(event.key)) {
        if (this->isKeybind(event.keys)) {
            keybindActions[0]({});
        }
    }
}

void ChunkBorder::onRender3D(Render3DEvent &event) {
    if (!this->isEnabled()) return;
    if (getOps<bool>("toggle") && !this->active) return;

    const auto player = SDK::clientInstance->getLocalPlayer();
    if (!player) return;

    const auto pos = player->getLerpedPosition();
    mce::MaterialPtr *material = MaterialUtils::getSelectionOverlay();
    MCDrawUtil3D dc(event.LevelRenderer, event.screenContext, material);

    const Vec3<float> anchor = Vec3{
        std::floor(pos.x / 16.0f) * 16.0f,
        0.0f,
        std::floor(pos.z / 16.0f) * 16.0f
    };

    const D2D1_COLOR_F cornerCol = getColor("corner");
    const D2D1_COLOR_F midCol = getColor("mid");
    const D2D1_COLOR_F adjCol = getColor("adj");

    const float vls = getOps<float>("vertLineSpacing");
    const int hls = getOps<int>("horizLineSpacing");

    std::vector<std::pair<Vec3<float>, Vec3<float>>> cornerLines;
    std::vector<std::pair<Vec3<float>, Vec3<float>>> midLines;
    std::vector<std::pair<Vec3<float>, Vec3<float>>> adjLines;

    const int verticalLineCount = chunkSize / hls;

    cornerLines.reserve(8);
    midLines.reserve((verticalLineCount * 4) + (((top - bottom) / vls) + 1) * 4);
    adjLines.reserve(12);

    for (int i = 0; i <= verticalLineCount; ++i) {
        const float offset = static_cast<float>(i * hls);
        const bool isCorner = i == 0 || i == verticalLineCount;
        const auto lineTarget = isCorner ? &cornerLines : &midLines;

        lineTarget->push_back({
            Vec3{anchor.x + offset, bottom, anchor.z},
            Vec3{anchor.x + offset, top, anchor.z}
        });
        lineTarget->push_back({
            Vec3{anchor.x + offset, bottom, anchor.z + chunkSize},
            Vec3{anchor.x + offset, top, anchor.z + chunkSize}
        });
        lineTarget->push_back({
            Vec3{anchor.x, bottom, anchor.z + offset},
            Vec3{anchor.x, top, anchor.z + offset}
        });
        lineTarget->push_back({
            Vec3{anchor.x + static_cast<float>(chunkSize), bottom, anchor.z + offset},
            Vec3{anchor.x + static_cast<float>(chunkSize), top, anchor.z + offset}
        });
    }

    for (float y = bottom; y <= top; y += vls) {
        midLines.push_back({
            Vec3{anchor.x, y, anchor.z},
            Vec3{anchor.x + chunkSize, y, anchor.z}
        });
        midLines.push_back({
            Vec3{anchor.x, y, anchor.z},
            Vec3{anchor.x, y, anchor.z + chunkSize}
        });
        midLines.push_back({
            Vec3{anchor.x + chunkSize, y, anchor.z},
            Vec3{anchor.x + chunkSize, y, anchor.z + chunkSize}
        });
        midLines.push_back({
            Vec3{anchor.x, y, anchor.z + chunkSize},
            Vec3{anchor.x + chunkSize, y, anchor.z + chunkSize}
        });
    }

    for (int x = -1; x <= 2; ++x) {
        for (int z = -1; z <= 2; ++z) {
            if (x >= 0 && x <= 1 && z >= 0 && z <= 1) continue;

            adjLines.push_back({
                Vec3{anchor.x + x * chunkSize, bottom, anchor.z + z * chunkSize},
                Vec3{anchor.x + x * chunkSize, top, anchor.z + z * chunkSize}
            });
        }
    }

    dc.drawLineListBatch(cornerLines, cornerCol);
    dc.drawLineListBatch(midLines, midCol);
    dc.drawLineListBatch(adjLines, adjCol);
}
