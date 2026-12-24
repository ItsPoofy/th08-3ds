// TH08 practice routes adapted from touhouworldcup/thprac 2ec74a5, thprac_th08.cpp and thprac_games_def.json.
/*
MIT License

Copyright (c) 2022 Ack

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/
enum SectionId
{
    TH08_ST1_MID1,
    TH08_ST1_MID2,
    TH08_ST1_BOSS1,
    TH08_ST1_BOSS2,
    TH08_ST1_BOSS3,
    TH08_ST1_BOSS4,
    TH08_ST1_LS,
    TH08_ST2_MID1,
    TH08_ST2_MID2,
    TH08_ST2_BOSS1,
    TH08_ST2_BOSS2,
    TH08_ST2_BOSS3,
    TH08_ST2_BOSS4,
    TH08_ST2_BOSS5,
    TH08_ST2_LS,
    TH08_ST3_MID1,
    TH08_ST3_MID2,
    TH08_ST3_BOSS1,
    TH08_ST3_BOSS2,
    TH08_ST3_BOSS3,
    TH08_ST3_BOSS4,
    TH08_ST3_BOSS5,
    TH08_ST3_BOSS6,
    TH08_ST3_LS,
    TH08_ST4A_BOSS1,
    TH08_ST4A_BOSS2,
    TH08_ST4A_BOSS3,
    TH08_ST4A_BOSS4,
    TH08_ST4A_BOSS5,
    TH08_ST4A_BOSS6,
    TH08_ST4A_BOSS7,
    TH08_ST4A_BOSS8,
    TH08_ST4A_BOSS9,
    TH08_ST4A_LS,
    TH08_ST4B_BOSS1,
    TH08_ST4B_BOSS2,
    TH08_ST4B_BOSS3,
    TH08_ST4B_BOSS4,
    TH08_ST4B_BOSS5,
    TH08_ST4B_BOSS6,
    TH08_ST4B_BOSS7,
    TH08_ST4B_BOSS8,
    TH08_ST4B_BOSS9,
    TH08_ST4B_LS,
    TH08_ST5_MID1,
    TH08_ST5_MID2,
    TH08_ST5_BOSS1,
    TH08_ST5_BOSS2,
    TH08_ST5_BOSS3,
    TH08_ST5_BOSS4,
    TH08_ST5_BOSS5,
    TH08_ST5_BOSS6,
    TH08_ST5_BOSS7,
    TH08_ST5_LS,
    TH08_ST6A_MID1,
    TH08_ST6A_MID2,
    TH08_ST6A_BOSS1,
    TH08_ST6A_BOSS2,
    TH08_ST6A_BOSS3,
    TH08_ST6A_BOSS4,
    TH08_ST6A_BOSS5,
    TH08_ST6A_BOSS6,
    TH08_ST6A_BOSS7,
    TH08_ST6A_BOSS8,
    TH08_ST6A_BOSS9,
    TH08_ST6A_LS,
    TH08_ST6B_MID1,
    TH08_ST6B_MID2,
    TH08_ST6B_BOSS1,
    TH08_ST6B_BOSS2,
    TH08_ST6B_BOSS3,
    TH08_ST6B_BOSS4,
    TH08_ST6B_BOSS5,
    TH08_ST6B_BOSS6,
    TH08_ST6B_BOSS7,
    TH08_ST6B_BOSS8,
    TH08_ST6B_BOSS9,
    TH08_ST6B_LS1,
    TH08_ST6B_LS2,
    TH08_ST6B_LS3,
    TH08_ST6B_LS4,
    TH08_ST6B_LS5,
    TH08_ST7_MID1,
    TH08_ST7_MID2,
    TH08_ST7_MID3,
    TH08_ST7_END_NS1,
    TH08_ST7_END_S1,
    TH08_ST7_END_NS2,
    TH08_ST7_END_S2,
    TH08_ST7_END_NS3,
    TH08_ST7_END_S3,
    TH08_ST7_END_NS4,
    TH08_ST7_END_S4,
    TH08_ST7_END_NS5,
    TH08_ST7_END_S5,
    TH08_ST7_END_NS6,
    TH08_ST7_END_S6,
    TH08_ST7_END_NS7,
    TH08_ST7_END_S7,
    TH08_ST7_END_NS8,
    TH08_ST7_END_S8,
    TH08_ST7_END_S9,
    TH08_ST7_END_S10,
    TH08_ST7_END_LS,
};
constexpr Section sections[] = {
    {0, 1, 15, false, "Mid 1"}, // TH08_ST1_MID1
    {0, 1, 12, true, "Mid 2"}, // TH08_ST1_MID2
    {0, 2, 15, false, "Boss 1"}, // TH08_ST1_BOSS1
    {0, 2, 15, true, "Boss 2"}, // TH08_ST1_BOSS2
    {0, 2, 15, false, "Boss 3"}, // TH08_ST1_BOSS3
    {0, 2, 15, true, "Boss 4"}, // TH08_ST1_BOSS4
    {0, 2, 14, true, "Last Spell"}, // TH08_ST1_LS
    {1, 1, 15, false, "Mid 1"}, // TH08_ST2_MID1
    {1, 1, 15, true, "Mid 2"}, // TH08_ST2_MID2
    {1, 2, 15, false, "Boss 1"}, // TH08_ST2_BOSS1
    {1, 2, 15, true, "Boss 2"}, // TH08_ST2_BOSS2
    {1, 2, 15, false, "Boss 3"}, // TH08_ST2_BOSS3
    {1, 2, 15, true, "Boss 4"}, // TH08_ST2_BOSS4
    {1, 2, 15, true, "Boss 5"}, // TH08_ST2_BOSS5
    {1, 2, 14, true, "Last Spell"}, // TH08_ST2_LS
    {2, 1, 15, false, "Mid 1"}, // TH08_ST3_MID1
    {2, 1, 15, true, "Mid 2"}, // TH08_ST3_MID2
    {2, 2, 15, false, "Boss 1"}, // TH08_ST3_BOSS1
    {2, 2, 14, true, "Boss 2"}, // TH08_ST3_BOSS2
    {2, 2, 15, true, "Boss 3"}, // TH08_ST3_BOSS3
    {2, 2, 15, false, "Boss 4"}, // TH08_ST3_BOSS4
    {2, 2, 15, true, "Boss 5"}, // TH08_ST3_BOSS5
    {2, 2, 15, true, "Boss 6"}, // TH08_ST3_BOSS6
    {2, 2, 14, true, "Last Spell"}, // TH08_ST3_LS
    {3, 2, 15, false, "Boss 1"}, // TH08_ST4A_BOSS1
    {3, 2, 15, true, "Boss 2"}, // TH08_ST4A_BOSS2
    {3, 2, 15, false, "Boss 3"}, // TH08_ST4A_BOSS3
    {3, 2, 15, true, "Boss 4"}, // TH08_ST4A_BOSS4
    {3, 2, 15, false, "Boss 5"}, // TH08_ST4A_BOSS5
    {3, 2, 15, true, "Boss 6"}, // TH08_ST4A_BOSS6
    {3, 2, 15, false, "Boss 7"}, // TH08_ST4A_BOSS7
    {3, 2, 15, true, "Boss 8"}, // TH08_ST4A_BOSS8
    {3, 2, 15, true, "Boss 9"}, // TH08_ST4A_BOSS9
    {3, 2, 14, true, "Last Spell"}, // TH08_ST4A_LS
    {4, 2, 15, false, "Boss 1"}, // TH08_ST4B_BOSS1
    {4, 2, 15, true, "Boss 2"}, // TH08_ST4B_BOSS2
    {4, 2, 15, false, "Boss 3"}, // TH08_ST4B_BOSS3
    {4, 2, 15, true, "Boss 4"}, // TH08_ST4B_BOSS4
    {4, 2, 15, false, "Boss 5"}, // TH08_ST4B_BOSS5
    {4, 2, 15, true, "Boss 6"}, // TH08_ST4B_BOSS6
    {4, 2, 15, false, "Boss 7"}, // TH08_ST4B_BOSS7
    {4, 2, 15, true, "Boss 8"}, // TH08_ST4B_BOSS8
    {4, 2, 15, true, "Boss 9"}, // TH08_ST4B_BOSS9
    {4, 2, 14, true, "Last Spell"}, // TH08_ST4B_LS
    {5, 1, 15, false, "Mid 1"}, // TH08_ST5_MID1
    {5, 1, 15, false, "Mid 2"}, // TH08_ST5_MID2
    {5, 2, 15, false, "Boss 1"}, // TH08_ST5_BOSS1
    {5, 2, 15, true, "Boss 2"}, // TH08_ST5_BOSS2
    {5, 2, 15, false, "Boss 3"}, // TH08_ST5_BOSS3
    {5, 2, 15, true, "Boss 4"}, // TH08_ST5_BOSS4
    {5, 2, 15, false, "Boss 5"}, // TH08_ST5_BOSS5
    {5, 2, 15, true, "Boss 6"}, // TH08_ST5_BOSS6
    {5, 2, 15, true, "Boss 7"}, // TH08_ST5_BOSS7
    {5, 2, 14, true, "Last Spell"}, // TH08_ST5_LS
    {6, 1, 15, false, "Mid 1"}, // TH08_ST6A_MID1
    {6, 1, 15, true, "Mid 2"}, // TH08_ST6A_MID2
    {6, 2, 15, false, "Boss 1"}, // TH08_ST6A_BOSS1
    {6, 2, 15, true, "Boss 2"}, // TH08_ST6A_BOSS2
    {6, 2, 15, false, "Boss 3"}, // TH08_ST6A_BOSS3
    {6, 2, 15, true, "Boss 4"}, // TH08_ST6A_BOSS4
    {6, 2, 15, false, "Boss 5"}, // TH08_ST6A_BOSS5
    {6, 2, 15, true, "Boss 6"}, // TH08_ST6A_BOSS6
    {6, 2, 15, false, "Boss 7"}, // TH08_ST6A_BOSS7
    {6, 2, 15, true, "Boss 8"}, // TH08_ST6A_BOSS8
    {6, 2, 15, true, "Boss 9"}, // TH08_ST6A_BOSS9
    {6, 2, 15, true, "Last Spell"}, // TH08_ST6A_LS
    {7, 1, 15, false, "Mid 1"}, // TH08_ST6B_MID1
    {7, 1, 15, true, "Mid 2"}, // TH08_ST6B_MID2
    {7, 2, 15, false, "Boss 1"}, // TH08_ST6B_BOSS1
    {7, 2, 15, true, "Boss 2"}, // TH08_ST6B_BOSS2
    {7, 2, 15, false, "Boss 3"}, // TH08_ST6B_BOSS3
    {7, 2, 15, true, "Boss 4"}, // TH08_ST6B_BOSS4
    {7, 2, 15, false, "Boss 5"}, // TH08_ST6B_BOSS5
    {7, 2, 15, true, "Boss 6"}, // TH08_ST6B_BOSS6
    {7, 2, 15, false, "Boss 7"}, // TH08_ST6B_BOSS7
    {7, 2, 15, true, "Boss 8"}, // TH08_ST6B_BOSS8
    {7, 2, 15, true, "Boss 9"}, // TH08_ST6B_BOSS9
    {7, 2, 15, true, "Last Spell1"}, // TH08_ST6B_LS1
    {7, 2, 15, true, "Last Spell2"}, // TH08_ST6B_LS2
    {7, 2, 15, true, "Last Spell3"}, // TH08_ST6B_LS3
    {7, 2, 15, true, "Last Spell4"}, // TH08_ST6B_LS4
    {7, 2, 15, true, "Last Spell5"}, // TH08_ST6B_LS5
    {8, 1, 16, true, "Mid 1"}, // TH08_ST7_MID1
    {8, 1, 16, true, "Mid 2"}, // TH08_ST7_MID2
    {8, 1, 16, true, "Mid 3"}, // TH08_ST7_MID3
    {8, 2, 16, false, "Boss 1"}, // TH08_ST7_END_NS1
    {8, 2, 16, true, "Boss 2"}, // TH08_ST7_END_S1
    {8, 2, 16, false, "Boss 3"}, // TH08_ST7_END_NS2
    {8, 2, 16, true, "Boss 4"}, // TH08_ST7_END_S2
    {8, 2, 16, false, "Boss 5"}, // TH08_ST7_END_NS3
    {8, 2, 16, true, "Boss 6"}, // TH08_ST7_END_S3
    {8, 2, 16, false, "Boss 7"}, // TH08_ST7_END_NS4
    {8, 2, 16, true, "Boss 8"}, // TH08_ST7_END_S4
    {8, 2, 16, false, "Boss 9"}, // TH08_ST7_END_NS5
    {8, 2, 16, true, "Boss 10"}, // TH08_ST7_END_S5
    {8, 2, 16, false, "Boss 11"}, // TH08_ST7_END_NS6
    {8, 2, 16, true, "Boss 12"}, // TH08_ST7_END_S6
    {8, 2, 16, false, "Boss 13"}, // TH08_ST7_END_NS7
    {8, 2, 16, true, "Boss 14"}, // TH08_ST7_END_S7
    {8, 2, 16, false, "Boss 15"}, // TH08_ST7_END_NS8
    {8, 2, 16, true, "Boss 16"}, // TH08_ST7_END_S8
    {8, 2, 16, true, "Boss 17"}, // TH08_ST7_END_S9
    {8, 2, 16, true, "Boss 18"}, // TH08_ST7_END_S10
    {8, 2, 16, true, "Last Spell"}, // TH08_ST7_END_LS
};
