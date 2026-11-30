/**
 * @file test_gwbasic_com.cpp
 * @brief GW-BASIC's communications files on the serial card's TL16C552A, phase 7g's G1 (hw/oodos.md, "7g: the
 *        plan"): OPEN "COMn:" setting the port's line by function 85, run from OODOS's CCP on backplane.machine.
 * @copyright Copyright (c) 2024-2026 Jefferson J. Hunt (MIT)
 *
 * As test_gwbasic_gfx does: oodos/gwbasic's Makefile builds GWBASIC.COM and GWBASIC.OVL into the build tree
 * (EMU_GWBASIC_BUILD, or GWBASIC_BUILD to try another build), OODOS.SYS boots (oodos_rig.h's CcpRig), both files go
 * on M: with the case's programs, and GW-BASIC runs one from its command line on its own screen (CON:'s output keeps
 * the CRT): screen mode, so the keys come from the USB card and COM1 is the program's alone once it is open (7g's
 * plan, risk 8; in console mode the rig types on COM1, and OPEN "COM1:" is Device unavailable there: CON: would have
 * no output device left). What each case expects is worked out here from the IBM BASIC Reference 3.0's OPEN "COM...
 * (pp. 226-231) and Appendix C, read for meaning, and the owner's answers to 7g's plan; the chip's side is read from
 * the emulated TL16C552A (its divisor, LCR, MCR) and OODOS's state (its flow control, the SCB's CON: vectors). Each
 * case names the failure on real hardware it guards and the broken build it was seen failing on.
 */

#include "harness.h"
#include "oodos_rig.h"

#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <map>
#include <string>
#include <vector>

using namespace ooe::test;
using namespace ooe::emu;
using namespace oodos_rig;
using namespace oodos_rig::ccp;

namespace
{
    const std::string BUILD = std::getenv("GWBASIC_BUILD") ? std::getenv("GWBASIC_BUILD") : EMU_GWBASIC_BUILD;

    std::vector<uint8_t> file(const std::string &name)
    {
        std::ifstream f(BUILD + "/" + name, std::ios::binary);
        return {std::istreambuf_iterator<char>(f), std::istreambuf_iterator<char>()};
    }

    // The video card's registers (revision 2), for the text GW-BASIC shows (test_gwbasic_gfx's way).
    constexpr uint16_t CTRL = 0xC480, L0 = 0xC490, L1 = 0xC4A0;
    constexpr uint16_t L_CONFIG = 0, L_MAP = 1;
    uint8_t reg(CcpRig &r, uint16_t a) { return r.machine->bus().peek(a); }
    uint16_t reg16(CcpRig &r, uint16_t a) { return static_cast<uint16_t>(reg(r, a) | reg(r, a + 1) << 8); }
    uint8_t card(CcpRig &r, uint32_t a) { return r.machine->video_card()->card_peek(a); }
    uint16_t text_layer(CcpRig &r) { return (reg(r, CTRL) & 0x04) ? L1 : L0; }
    uint32_t text_base(CcpRig &r) { return reg16(r, text_layer(r) + L_MAP) * 256u; }
    unsigned columns(CcpRig &r) { return (reg(r, text_layer(r) + L_CONFIG) & 7) == 1 ? 40 : 80; }

    /// Row `row` (from 0) of the text, its trailing blanks dropped, the "not typed" mark ($FF) a blank.
    std::string line(CcpRig &r, unsigned row)
    {
        const uint32_t base = text_base(r);
        const unsigned cols = columns(r);
        std::string s;
        for (unsigned c = 0; c < cols; ++c)
        {
            const char ch = static_cast<char>(card(r, base + row * cols * 2 + c * 2));
            s += static_cast<unsigned char>(ch) == 0xFF ? ' ' : ch;
        }
        while (!s.empty() && s.back() == ' ')
            s.pop_back();
        return s;
    }
    std::string screen(CcpRig &r, unsigned rows = 25)
    {
        std::string s;
        for (unsigned i = 0; i < rows; ++i)
            s += line(r, i) + "|";
        return s;
    }
    /// Run until some row of the text holds `text`. @return its row, or -1
    int until_row(CcpRig &r, const std::string &text, uint64_t budget = ms(4000))
    {
        const uint64_t end = r.cpu->cycles() + budget;
        while (r.cpu->cycles() < end)
        {
            for (unsigned i = 0; i < 25; ++i)
                if (line(r, i).find(text) != std::string::npos)
                    return static_cast<int>(i);
            r.run(ms(10));
        }
        std::printf("  never saw '%s' on the screen: %s\n", text.c_str(), screen(r).c_str());
        return -1;
    }

    /// A character's key on a US keyboard: its usage and whether it needs Shift. 0 none.
    std::pair<uint8_t, bool> usage(char ch)
    {
        static const std::string pairs = "1!2@3#4$5%6^7&8*9(0)\r\r\x1b\x1b\b\b\t\t  -_=+[{]}\\|~~;:'\"`~,<.>/?";
        if (ch >= 'a' && ch <= 'z')
            return {static_cast<uint8_t>(0x04 + ch - 'a'), false};
        if (ch >= 'A' && ch <= 'Z') // Caps Lock is on (GW-BASIC's own, at start-up): capitals unshifted
            return {static_cast<uint8_t>(0x04 + ch - 'A'), false};
        for (size_t i = 0; i < pairs.size(); ++i)
            if (pairs[i] == ch && !(i / 2 == 0x32 - 0x1E))
                return {static_cast<uint8_t>(0x1E + i / 2), (i & 1) != 0};
        return {0, false};
    }
    constexpr uint8_t SHIFT = 0xE1;
    void press(CcpRig &r, uint8_t use, uint8_t mod = 0)
    {
        UsbCard *usb = r.machine->usb_card();
        if (mod)
        {
            usb->key(mod, true);
            r.run(ms(10));
        }
        usb->key(use, true);
        r.run(ms(20));
        usb->key(use, false);
        r.run(ms(20));
        if (mod)
        {
            usb->key(mod, false);
            r.run(ms(10));
        }
    }
    void keys(CcpRig &r, const std::string &text)
    {
        for (const char ch : text)
        {
            const auto [u, shift] = usage(ch);
            REQUIRE(u != 0);
            press(r, u, shift ? SHIFT : 0);
        }
    }

    /// A program, its lines CR LF, as GW-BASIC loads an ASCII file.
    std::vector<uint8_t> prog(const std::vector<std::string> &lines)
    {
        std::string s;
        for (const std::string &l : lines)
            s += l + "\r\n";
        s += '\x1a';
        return bytes(s);
    }

    /// GW-BASIC's two files on M:, and each program as NAME.BAS (8 characters at most), then `command` typed at the
    /// CCP (M:GWBASIC M:NAME runs one). Until `until` shows on the screen: its row, or -1.
    int start(CcpRig &r, const std::string &command, const std::map<std::string, std::vector<std::string>> &progs,
              const std::string &until = "Ok")
    {
        const std::vector<uint8_t> com = file("GWBASIC.COM"), ovl = file("GWBASIC.OVL");
        CHECK(!com.empty() && !ovl.empty());
        if (com.empty() || ovl.empty())
            return -1;
        std::vector<MFile> files = {{0, "GWBASIC COM", com}, {0, "GWBASIC OVL", ovl}};
        for (const auto &[name, lines] : progs)
        {
            std::string n = name;
            n.resize(8, ' ');
            files.push_back({0, n + "BAS", prog(lines)});
        }
        r.put_m(files);
        const size_t from = r.out.size();
        r.type(command + "\r");
        CHECK(r.until(command + "\r\n", ms(2000), from));
        return until_row(r, until);
    }

    /// A link's labels (ld65's -Ln): a block's (p4.lbl).
    std::map<std::string, uint16_t> lbl_map(const std::string &lbl)
    {
        std::map<std::string, uint16_t> out;
        std::ifstream f(BUILD + "/" + lbl);
        std::string al, addr, name;
        while (f >> al >> addr >> name)
            if (al == "al" && name.size() > 1 && name[0] == '.')
                out[name.substr(1)] = static_cast<uint16_t>(std::stoul(addr, nullptr, 16));
        return out;
    }

    /// The SCB's word at `offset` (CON:'s vectors: $22 input, $24 output).
    uint16_t scb_word(CcpRig &r, unsigned offset)
    {
        return static_cast<uint16_t>(r.phys(SCB_PHYS + offset) | r.phys(SCB_PHYS + offset + 1) << 8);
    }
    /// OODOS's flow control for a port (serial.s's SERFLOW, SERFLOW2: bit 0 RTS/CTS on).
    bool flow(CcpRig &r, unsigned port) { return (r.phys(SYS_BLOCK_PHYS + sym("SERFLOW") + port) & 1) != 0; }

    constexpr uint8_t LCR_FORMAT = 0x3F; ///< LCR's bits 0-5: the data bits, the stop bits, the parity
    unsigned div(CcpRig &r, unsigned port = 0) { return r.com(port).divisor(); }
    unsigned fmt(CcpRig &r, unsigned port = 0) { return r.com(port).lcr() & LCR_FORMAT; }
    constexpr uint16_t TTY = 0x4000, CRT = 0x8000;
} // namespace

// The line as the manual has it (pp. 226-231): OPEN "COM1:" with no options is 300 bps, even parity, 7 data bits, 1
// stop bit; the divisor of 115,200 the PC's (384), LCR 7-E-1 ($1A); and it stays so while the file is open. Before
// the OPEN, TTY's own (19,200: 6, 8-N-1, flow control on). Guards a program's OPEN talking 19,200 to a modem set for
// 300 (7c's line, never set). Seen failing with INICOM's SR_SETLINE left out (the divisor stayed 6).
TEST(open_sets_the_line_the_manual_s_defaults)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t", {{"T", {"10 OPEN \"COM1:\" AS #1", "20 PRINT \"OPEN\"", "30 GOTO 30"}}},
                  "OPEN") >= 0);
    CHECK_EQ(div(r), 384u);
    CHECK_EQ(fmt(r), 0x1Au);
    CHECK(r.com(0).dtr());
    CHECK(r.com(0).rts());
    CHECK(flow(r, 0)); // CS1000, the default: RTS/CTS
}

// Each option reaches the chip (pp. 226-231): the speed as its divisor of 115,200 (the PC's: 1200 96, 110 1047, 75
// 1536, the OO-1's 19,200 6); N, O, E as LCR's parity bits, M and S as stick parity (odd stuck is mark, even stuck
// space: the 16550's rule); the data bits 5-8; the stop bits, 2 by default at 75 and 110 bps, and 2 asked for with 5
// data bits (the manual's 1-1/2: the chip's SL_2STOP with 5 bits). 7g's review r1, R10: 4 data bits, which the
// source's parse takes, and the source's 1.5 with 6-8 data bits, which the chip can't give, are Illegal function
// call, and leave the line as it was. Each file closed before the next. Guards a terminal or modem set by the
// manual's options receiving garbage. Seen failing with mark and space swapped (PARTAB's 3 and 4).
TEST(each_option_reaches_the_chip)
{
    CcpRig r;
    REQUIRE(r.ok);
    const std::vector<std::pair<std::string, std::pair<unsigned, unsigned>>> cases = {
        {"1200,N,8", {96, 0x03}},     {"110,O,5", {1047, 0x0C}},  {"75,M,6", {1536, 0x2D}},
        {"300,S,7,1", {384, 0x3A}},   {"19200,N,8,2", {6, 0x07}}, {"300,N,5,1.5", {384, 0x04}},
        {"9600,E,8,1", {12, 0x1B}},   {"300,O,7,2", {384, 0x0E}}, {"600,,8", {192, 0x1B}},
    };
    std::map<std::string, std::vector<std::string>> progs;
    for (size_t i = 0; i < cases.size(); ++i)
        progs["T" + std::to_string(i)] = {"10 OPEN \"COM1:" + cases[i].first + "\" AS #1", "20 PRINT \"OPEN" +
                                              std::to_string(i) + "\"",
                                          "30 IF INKEY$=\"\" THEN 30", "40 CLOSE:PRINT \"DONE" + std::to_string(i) +
                                              "\""};
    progs["F"] = {"10 ON ERROR GOTO 100", "20 OPEN \"COM1:300,N,4\" AS #1", "30 OPEN \"COM1:9600,N,8,1.5\" AS #1",
                  "40 PRINT \"END\":END", "100 PRINT \"E\";ERR;:RESUME NEXT"};
    REQUIRE(start(r, "m:gwbasic", progs) >= 0);
    for (size_t i = 0; i < cases.size(); ++i)
    {
        keys(r, "RUN \"M:T" + std::to_string(i) + "\"\r");
        REQUIRE(until_row(r, "OPEN" + std::to_string(i)) >= 0);
        if (div(r) != cases[i].second.first || (fmt(r)) != cases[i].second.second)
            std::printf("  COM1:%s: divisor %u, LCR $%02X\n", cases[i].first.c_str(), div(r), fmt(r));
        CHECK_EQ(div(r), cases[i].second.first);
        CHECK_EQ(fmt(r), cases[i].second.second);
        press(r, usage('X').first);
        REQUIRE(until_row(r, "DONE" + std::to_string(i)) >= 0);
        keys(r, "CLS\r");
        r.run(ms(200));
    }
    keys(r, "RUN \"M:F\"\r");
    const int row = until_row(r, "END");
    CHECK(row >= 0);
    CHECK(screen(r).find("E 5 E 5 END") != std::string::npos);
    CHECK_EQ(div(r), 6u); // TTY's own, untouched by the refusals
    CHECK_EQ(fmt(r), 0x03u);
}

// RS (the manual's p. 228, Appendix C's C-6): RTS held low while the file is open, flow control off (OODOS would
// raise and drop RTS itself), and CS0 its default; DTR up. CS0 without RS: flow control off (CTS isn't looked at),
// RTS up. Guards a modem that RS is meant to keep quiet being told to send, and a 3-wire cable's CTS stopping every
// byte. Seen failing with RS leaving flow control on.
TEST(rs_holds_rts_low_and_cs0_turns_flow_off)
{
    CcpRig r;
    REQUIRE(r.ok);
    std::map<std::string, std::vector<std::string>> progs;
    progs["RS"] = {"10 OPEN \"COM1:9600,N,8,1,RS\" AS #1", "20 PRINT \"RS\"", "30 IF INKEY$=\"\" THEN 30",
                   "40 CLOSE:PRINT \"DONE1\""};
    progs["CS0"] = {"10 OPEN \"COM1:9600,N,8,1,CS0\" AS #1", "20 PRINT \"CS0\"", "30 IF INKEY$=\"\" THEN 30",
                    "40 CLOSE:PRINT \"DONE2\""};
    REQUIRE(start(r, "m:gwbasic m:rs", progs, "RS") >= 0);
    CHECK(!r.com(0).rts());
    CHECK(r.com(0).dtr());
    CHECK(!flow(r, 0));
    press(r, usage('X').first);
    REQUIRE(until_row(r, "DONE1") >= 0);
    CHECK(r.com(0).rts()); // put back: TTY's flow control, RTS up
    CHECK(flow(r, 0));
    keys(r, "RUN \"M:CS0\"\r");
    REQUIRE(until_row(r, "CS0") >= 0);
    CHECK(r.com(0).rts());
    CHECK(!flow(r, 0));
    press(r, usage('X').first);
    REQUIRE(until_row(r, "DONE2") >= 0);
    CHECK(flow(r, 0));
}

// OPEN "COM1:" takes TTY out of CON:'s input and output while the file is open, and CLOSE puts both back (7g's plan,
// question 3 (c), the owner's "as recommended"): before, CRT and TTY in each; while open, CRT alone; after CLOSE, as
// before. While it is open, a key pressed on the USB keyboard as bytes stream in doesn't take one of them: KEYEV's
// drain (function 11, then 6: hw/oodos.md, "the cooked keys") reads CON:, which no longer has COM1. Guards a game
// reading a modem while its player presses keys losing the modem's bytes, and the console left without its terminal
// after the program. Seen failing with TRMCOM not putting the vectors back.
TEST(open_com1_takes_tty_out_of_con_and_close_puts_it_back)
{
    CcpRig r;
    REQUIRE(r.ok);
    std::map<std::string, std::vector<std::string>> progs;
    progs["T"] = {"10 OPEN \"COM1:9600,N,8\" AS #1", "20 PRINT \"OPEN\"", "30 A$=INPUT$(40,#1)",
                  "40 PRINT \"<\";A$;\">\"", "50 IF INKEY$=\"\" THEN 50", "60 CLOSE:PRINT \"CLOSED\""};
    const std::vector<uint8_t> none;
    REQUIRE(start(r, "m:gwbasic", progs) >= 0);
    const uint16_t in = scb_word(r, 0x22), out = scb_word(r, 0x24);
    CHECK_EQ(in, CRT | TTY);
    CHECK_EQ(out, CRT | TTY);
    keys(r, "RUN \"M:T\"\r");
    REQUIRE(until_row(r, "OPEN") >= 0);
    CHECK_EQ(scb_word(r, 0x22), CRT);
    CHECK_EQ(scb_word(r, 0x24), CRT);
    const std::string sent = "0123456789abcdefghijABCDEFGHIJ0123456789";
    r.com(0).send_paced(sent);
    r.run(ms(10));
    press(r, usage('Q').first); // a key while the bytes come: its drain mustn't take one
    REQUIRE(until_row(r, "<" + sent + ">", ms(3000)) >= 0);
    press(r, usage('X').first);
    REQUIRE(until_row(r, "CLOSED") >= 0);
    CHECK_EQ(scb_word(r, 0x22), in);
    CHECK_EQ(scb_word(r, 0x24), out);
}

// CLOSE puts the line back as the OPEN found it (7g's plan, G1b): TTY's 19,200 8-N-1 with flow control, so the
// console's terminal on COM1 works again after a program's 300 7-E-1 file. And END, which closes every file, the
// same. Guards a terminal left unusable after a BASIC program ends. Seen failing with INICOM's SR_SETLINE left out
// (the line never changed, so the OPEN's check fails first) and with TRMCOM not putting the line back.
TEST(close_puts_the_line_back)
{
    CcpRig r;
    REQUIRE(r.ok);
    std::map<std::string, std::vector<std::string>> progs;
    progs["T"] = {"10 OPEN \"COM1:\" AS #1", "20 PRINT \"OPEN\"", "30 IF INKEY$=\"\" THEN 30",
                  "40 CLOSE #1:PRINT \"CLOSED\"", "50 IF INKEY$=\"\" THEN 50",
                  "60 OPEN \"COM1:1200,O,7,2,RS\" AS #2:PRINT \"AGAIN\"", "70 IF INKEY$=\"\" THEN 70", "80 END"};
    REQUIRE(start(r, "m:gwbasic", progs) >= 0);
    const unsigned div0 = div(r), lcr0 = fmt(r);
    CHECK_EQ(div0, 6u);
    CHECK_EQ(lcr0, 0x03u);
    keys(r, "RUN \"M:T\"\r");
    REQUIRE(until_row(r, "OPEN") >= 0);
    CHECK_EQ(div(r), 384u);
    press(r, usage('X').first);
    REQUIRE(until_row(r, "CLOSED") >= 0);
    CHECK_EQ(div(r), div0);
    CHECK_EQ(fmt(r), lcr0);
    CHECK(flow(r, 0));
    CHECK(r.com(0).rts());
    press(r, usage('X').first);
    REQUIRE(until_row(r, "AGAIN") >= 0);
    CHECK_EQ(div(r), 96u);
    CHECK(!r.com(0).rts());
    press(r, usage('X').first);
    r.run(ms(500));
    CHECK_EQ(div(r), div0); // END's CLSALL
    CHECK_EQ(fmt(r), lcr0);
    CHECK(flow(r, 0));
    CHECK(r.com(0).rts());
    CHECK_EQ(scb_word(r, 0x22), CRT | TTY);
    CHECK_EQ(scb_word(r, 0x24), CRT | TTY);
}

// COM1: as a file (GIOCOM.ASM's COMOPN, COMSIN, COMSOT, COMEOF, COMLOC, COMLOF, COMCLS), by hand from the source:
// the bytes a PRINT # and CLOSE send, as the device hands them to the OEM's SNDCOM (p7/com.s), and those a program reads, sent by the far end. A file is binary unless ASC is given: no ^Z at its CLOSE, and EOF true while no
// byte waits; but its CR LF and width rules still apply (COMSOT: BIN not given), with no LF after a CR unless LF is
// given (CMOUT1 eats an LF straight after a CR). ASCII: a ^Z at CLOSE, and a ^Z received is its end. Moved from
// test_gwbasic_files' console-mode case (7g's plan, the expectation changes: OPEN "COM1:" takes TTY out of CON:,
// so console mode can't open it), in screen mode; R10: the source's 1.5 stop bits with 8 data bits is now Illegal
// function call. Guards a serial printer or terminal getting doubled or missing line ends. Seen failing with
// CMOUT1's LF test left out (an LF after each CR).
TEST(com1_files_send_and_receive_as_the_source_says)
{
    CcpRig r;
    REQUIRE(r.ok);
    const std::vector<std::pair<std::string, std::string>> sends = {
        {"OPEN \"COM1:\" AS #1:PRINT #1,\"HI\";CHR$(13);CHR$(10);\"X\":CLOSE", "HI\rX\r"},
        {"OPEN \"COM1:9600,N,8,1,LF,ASC\" AS #1:PRINT #1,\"A\":CLOSE", "A\r\n\x1a"},
        {"OPEN \"COM1:110,O,5\" FOR OUTPUT AS #1:PRINT #1,\"B\":CLOSE", "B\r"},
        {"OPEN \"COM1:75,M,6\" AS #1:PRINT #1,\"C\";:CLOSE", "C"},
        {"OPEN \"COM1:19200,S,8,2,RS,CS,DS2,CD5,BIN\" AS #1:PRINT #1,\"D\";CHR$(13);:CLOSE", "D\r"},
        {"OPEN \"COM1:1 2 0 0,,7\" AS #1:PRINT #1,STRING$(3,\"e\"):CLOSE", "eee\r"},
    };
    std::map<std::string, std::vector<std::string>> progs;
    for (size_t i = 0; i < sends.size(); ++i)
        progs["S" + std::to_string(i)] = {"10 " + sends[i].first, "20 PRINT \"SENT" + std::to_string(i) + "\""};
    progs["F"] = {"10 ON ERROR GOTO 100", "20 OPEN \"COM1:9600,N,8,1.5,LF,ASC\" AS #1",
                  "30 PRINT \"END\":END", "100 PRINT \"E\";ERR:RESUME NEXT"};
    progs["IN"] = {"10 OPEN \"COM1:300,N,8,1\" AS #1", "20 PRINT #1,\"HI\"", "30 PRINT \"a\";:A$=INPUT$(1,#1)",
                   "40 PRINT \"<\";A$;\">\";LOC(1);LOF(1)",
                   "50 PRINT \"b\";:LINE INPUT #1,B$:PRINT \"[\";B$;\"]\";LOC(1);INPUT$(1,#1);EOF(1)",
                   "55 CLOSE:OPEN \"COM1:,,,,ASC\" AS #2:PRINT \"c\";:PRINT EOF(2);EOF(2):CLOSE",
                   "60 PRINT \"DONE\""};
    REQUIRE(start(r, "m:gwbasic", progs) >= 0);
    // Each byte as the device hands it to the OEM's SNDCOM (its A at P7's SNDCOM, W3 holding P7: its jump table
    // P7's image's), since the far end's view depends on the line: 5 data bits keep only a byte's low 5.
    const std::map<std::string, uint16_t> p7 = lbl_map("p7.lbl");
    REQUIRE(p7.count("SNDCOM") == 1);
    const std::vector<uint8_t> image = file("p7.bin");
    REQUIRE(image.size() > 28);
    std::string got;
    r.watch = [&](uint16_t pc) {
        if (pc != p7.at("SNDCOM"))
            return;
        for (uint16_t a = 4; a < 28; ++a)
            if (r.machine->bus().peek(static_cast<uint16_t>(0xC800 + a)) != image[a])
                return;
        got += static_cast<char>(r.cpu->regs().a);
    };
    for (size_t i = 0; i < sends.size(); ++i)
    {
        keys(r, "CLS\r");
        r.run(ms(200));
        got.clear();
        keys(r, "RUN \"M:S" + std::to_string(i) + "\"\r");
        REQUIRE(until_row(r, "SENT" + std::to_string(i), ms(6000)) >= 0);
        if (got != sends[i].second)
            std::printf("  %s:\n    got  '%s'\n    want '%s'\n", sends[i].first.c_str(), vis(got).c_str(),
                        vis(sends[i].second).c_str());
        CHECK_EQ(vis(got), vis(sends[i].second));
    }
    keys(r, "CLS\r");
    keys(r, "RUN \"M:F\"\r");
    REQUIRE(until_row(r, "END") >= 0);
    CHECK(screen(r).find("E 5|END|") != std::string::npos);
    // Input: the far end sends as the program waits for each part.
    keys(r, "CLS\r");
    r.run(ms(200));
    got.clear();
    keys(r, "RUN \"M:IN\"\r");
    REQUIRE(until_row(r, "a") >= 0);
    r.com(0).send_paced("Q");
    REQUIRE(until_row(r, "b") >= 0);
    r.com(0).send_paced("hello\rx");
    REQUIRE(until_row(r, "c") >= 0);
    r.com(0).send_paced("\x1a");
    REQUIRE(until_row(r, "DONE") >= 0);
    r.watch = nullptr;
    CHECK_EQ(vis(got), vis("HI\r\x1a"));
    const std::string s = screen(r);
    for (const char *want : {"|a<Q> 0  1|", "|b[hello] 1 x-1|", "|c-1 -1|"})
    {
        if (s.find(want) == std::string::npos)
            std::printf("  want '%s' on: %s\n", want, s.c_str());
        CHECK(s.find(want) != std::string::npos);
    }
}

int main()
{
    return run_all();
}
