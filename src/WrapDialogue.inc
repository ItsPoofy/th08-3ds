// Included in Dialogue::line. Keep each script line's timing and selection color.
auto &rows = Th08Ctr::Menu::lineRows;
int row = 0;
for (int i = 0; i < index; ++i)
    row += rows[i];
for (int i = index; i < 4; ++i)
    rows[i] = 0;

for (char *begin = text; *begin && row < 13; ) {
    auto strip = vm;
    if (!sprite(strip, context.text, Th08Ctr::Menu::dialogueSprite(row)))
        return false;
    char *end = Th08Ctr::Menu::DialogueLineEnd(begin, strip);
    const char saved = *end;
    *end = 0;
    text_writer.draw(strip, TextAlignment::Left, state.colors[color],
                     state.outline_colors[color], begin);
    ++rows[index];
    ++row;
    *end = saved;
    begin = end;
    while (*begin == ' ')
        ++begin;
}
