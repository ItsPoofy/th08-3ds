// Included in Dialogue::draw so the original message VMs retain script state.
if (Th08Ctr::Menu::options.layout == 0) {
    const float fade = Th08Ctr::Menu::dialoguePanel;
    if (fade > 0) {
        constexpr float top = 464.f - 64.f * 448.f / 240.f;
        const float opacity = fade * fade * (3 - 2 * fade);
        const u32 upper = u32(208 * opacity) << 24;
        const u32 lower = u32(144 * opacity) << 24;
        const UntexturedVertex panel[] = {
            {{32, top, 0}, 1, upper}, {{416, top, 0}, 1, upper},
            {{32, 464, 0}, 1, lower}, {{416, 464, 0}, 1, lower}};
        renderer.draw_gui_strip(panel);
        if (state.message >= 0 && state.textbox_visible && !display.clear_frames) {
            for (int i = 0; i < 4; ++i) {
                // Skipping waits can use the two intro slots for additional text.
                const float width = Th08Ctr::Menu::lineWidths[i];
                auto line = i < 2 ? state.lines[i] : state.intro[i - 2];
                if (!width || !line.visible || !line.loadedSprite)
                    continue;
                line.pos.x = 48;
                line.pos.y = top + 10 + 28 * i;
                line.anchor = 3;
                line.scale.x = width > 220 ? 352.f / width : 1.6f;
                line.scale.y = 1.6f;
                renderer.draw_no_rotation(line);
            }
        }
    }
    return state.message < 0 ? -1 : 0;
}
