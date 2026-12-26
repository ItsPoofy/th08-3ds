// Included in Dialogue::draw so the original message VMs retain script state.
if (Th08Ctr::Menu::options.layout == 0) {
    const float fade = Th08Ctr::Menu::dialoguePanel;
    if (fade > 0) {
        const auto &rows = Th08Ctr::Menu::lineRows;
        const int total = rows[0] + rows[1] + rows[2] + rows[3];
        const float top = 464.f - 64.f * 448.f / 240.f - (total > 4 ? 28 * (total - 4) : 0);
        const float opacity = fade * fade * (3 - 2 * fade);
        const u32 upper = u32(208 * opacity) << 24;
        const u32 lower = u32(144 * opacity) << 24;
        const UntexturedVertex panel[] = {
            {{32, top, 0}, 1, upper}, {{416, top, 0}, 1, upper},
            {{32, 464, 0}, 1, lower}, {{416, 464, 0}, 1, lower}};
        renderer.draw_gui_strip(panel);
        if (state.message >= 0 && state.textbox_visible && !display.clear_frames) {
            int row = 0;
            for (int i = 0; i < 4; ++i) {
                auto line = i < 2 ? state.lines[i] : state.intro[i - 2];
                for (int part = 0; part < rows[i]; ++part, ++row) {
                    if (!line.visible || !sprite(line, context.text, Th08Ctr::Menu::dialogueSprite(row)))
                        continue;
                    line.pos.x = 48;
                    line.pos.y = top + 6 + 28 * row;
                    line.anchor = 3;
                    line.scale.x = line.scale.y = 1.6f;
                    renderer.draw_no_rotation(line);
                }
            }
        }
    }
    return state.message < 0 ? -1 : 0;
}
