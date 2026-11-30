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
#include "gw_timing.h"

#include <cstdio>
#include <cstdlib>
#include <functional>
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
// so console mode can't open it), in screen mode, LOF since G1c the ring's room (255 with none waiting, where main's
// AUX: gave 1); R10: the source's 1.5 stop bits with 8 data bits is now Illegal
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
    for (const char *want : {"|a<Q> 0  255|", "|b[hello] 1 x-1|", "|c-1 -1|"})
    {
        if (s.find(want) == std::string::npos)
            std::printf("  want '%s' on: %s\n", want, s.c_str());
        CHECK(s.find(want) != std::string::npos);
    }
}

// LOC, LOF and EOF on the ring (the manual's pp. 87, 170, 175; Appendix C, C-2): LOC the bytes waiting in the
// port's ring, the FIFO's taken in first (SR_STATUS: so a tail below the FIFO's trigger counts at once), LOF the room
// left (the manual's size less LOC; the OO-1's ring holds 255), EOF -1 when none waits (a binary file). Guards the
// manual's "WHILE NOT EOF / INPUT$(LOC(1))" loop reading nothing, or reading past what came. Seen failing with
// STACOM by function 7 (main's: LOC 0 or 1).
TEST(loc_lof_and_eof_count_the_ring)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 OPEN \"COM1:9600,N,8\" AS #1", "20 PRINT \"OPEN\"", "30 IF INKEY$=\"\" THEN 30",
                          "40 PRINT \"QA\";LOC(1);LOF(1);EOF(1)", "50 A$=INPUT$(3,#1):PRINT \"QB\";A$;LOC(1);LOF(1)",
                          "60 A$=INPUT$(7,#1):PRINT \"QC\";A$;LOC(1);LOF(1);EOF(1)"}}},
                  "OPEN") >= 0);
    r.com(0).send_paced("0123456789");
    r.run(ms(40));
    CHECK_EQ(r.com(0).paced_waiting(), 0u);
    press(r, usage('X').first);
    REQUIRE(until_row(r, "QC") >= 0);
    const std::string s = screen(r);
    for (const char *want : {"|QA 10  245  0|", "|QB012 7  248|", "|QC3456789 0  255 -1|"})
    {
        if (s.find(want) == std::string::npos)
            std::printf("  want '%s' on: %s\n", want, s.c_str());
        CHECK(s.find(want) != std::string::npos);
    }
}

// OPEN empties the ring (7g's review r1, R12; SR_FLUSH): bytes that came before the OPEN, while the console had COM1,
// aren't the file's: LOC(1) 0 after it, and the next byte read is the first sent after it. Guards a program reading a
// stale burst from before it opened the line. Seen failing with INICOM's SR_FLUSH left out.
TEST(bytes_from_before_the_open_are_dropped)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic", {{"T", {"5 PRINT \"QW\":T=TIMER:WHILE TIMER<T+.5:WEND",
                                          "10 OPEN \"COM1:19200,N,8\" AS #1", "20 PRINT \"QL\";LOC(1)",
                                          "30 A$=INPUT$(1,#1):PRINT \"<\";A$;\">\""}}}) >= 0);
    keys(r, "RUN \"M:T\"\r");
    REQUIRE(until_row(r, "QW") >= 0);
    r.com(0).send_paced("stale"); // while the program waits, no key pressed (a key's drain would take them)
    REQUIRE(until_row(r, "QL") >= 0);
    r.com(0).send_paced("N");
    const int lt = until_row(r, "<");
    if (lt < 0)
        std::printf("  paced %zu, rx %u, overruns %llu, rts %d\n", r.com(0).paced_waiting(), r.com(0).rx_count(),
                    static_cast<unsigned long long>(r.com(0).overruns()), r.com(0).rts());
    REQUIRE(lt >= 0);
    CHECK(screen(r).find("|QW|QL 0|<N>|") != std::string::npos);
}

// Bytes lost (Appendix C, C-9 item 2a; the manual's error 69): a sender that ignores RTS keeps sending while the
// program reads nothing, past the ring's 255 and the FIFO's 16, so the chip loses some (overruns() counts them, and
// OODOS's lost count rises); the read that follows is Communication buffer overflow, ERR 69 under ON ERROR, within 16
// bytes. Then, the error taken, the rest reads on. Guards a program that falls behind a modem believing it lost
// nothing. Seen failing with STATUS's overflow test left out (the lost count's and the chip's overrun's).
TEST(lost_bytes_are_a_communication_buffer_overflow)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 ON ERROR GOTO 100", "20 OPEN \"COM1:9600,N,8,1,CS0\" AS #1", "30 PRINT \"OPEN\"",
                          "40 IF INKEY$=\"\" THEN 40", "50 FOR I=1 TO 300:A$=INPUT$(1,#1):N=N+1:NEXT", "60 END",
                          "100 PRINT \"E\";ERR;N:END"}}},
                  "OPEN") >= 0);
    r.com(0).send_paced(std::string(300, 'z'), 0, false);
    r.run(ms(400));
    CHECK(r.com(0).overruns() > 0);
    press(r, usage('X').first);
    REQUIRE(until_row(r, "E") >= 0);
    const std::string s = screen(r);
    const size_t at = s.find("|E 69 ");
    CHECK(at != std::string::npos);
    if (at != std::string::npos)
        CHECK(std::atoi(s.c_str() + at + 6) <= 16);
    else
        std::printf("  %s\n", s.c_str());
}

// A framing error or a break on a byte received (Appendix C, C-9 item 2b): Device I/O error, ERR 57, raised at the
// read after the port's status shows it (taken when a read finds the ring empty, or every 16th byte). A parity error
// alone isn't (no PE: the plan's question 3), and the bytes read as they came. Guards line noise read as good data.
// Seen failing with STATUS's framing and break test left out.
TEST(a_framing_error_or_a_break_is_a_device_io_error)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 ON ERROR GOTO 100", "20 OPEN \"COM1:9600,N,8\" AS #1", "30 PRINT \"OPEN\"",
                          "40 IF INKEY$=\"\" THEN 40", "50 FOR I=1 TO 4:A$=INPUT$(1,#1):PRINT A$;:NEXT:PRINT",
                          "60 GOTO 40", "100 PRINT \"E\";ERR;:RESUME NEXT"}}},
                  "OPEN") >= 0);
    using UC = UartChannel;
    for (const uint8_t err : {UC::LSR_FE, UC::LSR_BI, UC::LSR_PE})
    {
        CHECK(r.com(0).receive('a', 0));
        CHECK(r.com(0).receive('b', err));
        CHECK(r.com(0).receive('c', 0));
        if (err == UC::LSR_PE)
            CHECK(r.com(0).receive('d', 0));
        r.run(ms(10));
        press(r, usage('X').first);
        r.run(ms(400));
    }
    const std::string s = screen(r);
    size_t n = 0;
    for (size_t at = s.find("E 57"); at != std::string::npos; at = s.find("E 57", at + 1))
        ++n;
    if (n != 2 || s.find("|abcd|") == std::string::npos)
        std::printf("  %s\n", s.c_str());
    CHECK_EQ(n, 2u);                                // framing, break
    CHECK(s.find("|abcd|") != std::string::npos); // parity alone: read as it came
}

// CS, DS and CD at OPEN (the manual's p. 228; Appendix C, C-9 item 1): each watched line waited for its ms, then
// Device timeout; CS1000 with CTS low times out after about a second (by the event area's ms, the cycles between
// the OPEN and its error within a bound); with no cable, the defaults (CS1000, DS1000) time out; CD5 with DCD low;
// DS0 and CS0 (and CD's default 0) with no cable open. And each failed OPEN puts back what it set (7g's review r1,
// R3): CON:'s vectors and the line as before it, after two tries under ON ERROR, and after SYSTEM. Guards a program
// hanging on a dead modem, and the console's terminal left cut off by a failed OPEN. Seen failing with WAITLN's
// timeout left out (no error: the case's bound) and with INICOM's put-back on the timeout left out.
TEST(cs_ds_and_cd_time_out)
{
    CcpRig r;
    REQUIRE(r.ok);
    std::map<std::string, std::vector<std::string>> progs;
    progs["CS"] = {"10 ON ERROR GOTO 100", "20 PRINT \"GO\"", "30 OPEN \"COM1:9600,N,8\" AS #1", "40 PRINT \"OPEN\":END",
                   "100 PRINT \"E\";ERR:END"};
    progs["CD"] = {"10 ON ERROR GOTO 100", "20 OPEN \"COM1:9600,N,8,1,CD5\" AS #1", "30 PRINT \"OPEN\":END",
                   "100 PRINT \"E\";ERR;:T=T+1:IF T<3 THEN RESUME ELSE END"};
    progs["NO"] = {"10 ON ERROR GOTO 100", "20 OPEN \"COM1:9600,N,8,1,DS0,CS0\" AS #1", "30 PRINT \"OPEN\":END",
                   "100 PRINT \"E\";ERR:END"};
    REQUIRE(start(r, "m:gwbasic", progs) >= 0);
    const uint16_t in = scb_word(r, 0x22), out = scb_word(r, 0x24);
    const unsigned d0 = div(r), f0 = fmt(r);
    r.com(0).set_cts(false);
    keys(r, "RUN \"M:CS\"\r");
    REQUIRE(until_row(r, "GO") >= 0);
    const uint64_t from = r.cpu->cycles();
    REQUIRE(until_row(r, "E 24", ms(3000)) >= 0);
    const double took = static_cast<double>(r.cpu->cycles() - from) / static_cast<double>(ms(1));
    std::printf("  CS1000 with CTS low: Device timeout after %.0f ms\n", took);
    CHECK(took >= 950);
    CHECK(took <= 1300);
    CHECK_EQ(scb_word(r, 0x22), in);
    CHECK_EQ(div(r), d0);
    r.com(0).set_cts(true);
    r.com(0).set_dcd(false);
    keys(r, "CLS\r");
    keys(r, "RUN \"M:CD\"\r");
    REQUIRE(until_row(r, "E 24 E 24 E 24") >= 0);
    CHECK_EQ(scb_word(r, 0x22), in); // three failed OPENs: what was set put back each time
    CHECK_EQ(scb_word(r, 0x24), out);
    CHECK_EQ(div(r), d0);
    CHECK_EQ(fmt(r), f0);
    r.com(0).set_cable(false);
    keys(r, "CLS\r");
    keys(r, "RUN \"M:CS\"\r");
    REQUIRE(until_row(r, "E 24", ms(3000)) >= 0);
    keys(r, "CLS\r");
    keys(r, "RUN \"M:NO\"\r");
    REQUIRE(until_row(r, "OPEN") >= 0);
    r.com(0).set_cable(true);
    keys(r, "SYSTEM\r");
    r.run(ms(500));
    CHECK_EQ(scb_word(r, 0x22), in); // END closed it, SYSTEM left it so
    CHECK_EQ(scb_word(r, 0x24), out);
    CHECK_EQ(div(r), d0);
}

// DSR lost while reading (Appendix C, C-9 item 2c): with DS's time not 0 (the default DS1000), a read that finds DSR
// down is Device fault, ERR 25. With DS0 it isn't looked at. Guards a program reading on after the modem hung up.
// Seen failing with LINES' DSR test left out.
TEST(dsr_lost_while_reading_is_a_device_fault)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 ON ERROR GOTO 100", "20 OPEN \"COM1:9600,N,8\" AS #1", "30 PRINT \"OPEN\"",
                          "40 IF INKEY$=\"\" THEN 40", "50 A$=INPUT$(1,#1):PRINT \"GOT\";A$:END",
                          "100 PRINT \"E\";ERR:END"}}},
                  "OPEN") >= 0);
    r.com(0).set_dsr(false);
    press(r, usage('X').first);
    REQUIRE(until_row(r, "E 25") >= 0);
}

// The modem lines before each byte written (7g's review r1, R11; Appendix C, C-10 item 3b): with RS and CS500 (flow
// control off, so OODOS's own CTS gate is off too), CTS dropped while a PRINT # goes out: GW-BASIC waits 500 ms for it,
// then Device timeout, ERR 24. Guards a printer that drops CTS when its buffer is full getting bytes it can't take.
// Seen failing with SNDCOM's WAITLN left out (the bytes went).
TEST(rs_with_cs_and_cts_dropped_while_printing_is_a_device_timeout)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 ON ERROR GOTO 100", "20 OPEN \"COM1:9600,N,8,1,RS,CS500\" AS #1", "30 PRINT \"OPEN\"",
                          "40 IF INKEY$=\"\" THEN 40", "50 PRINT #1,\"ABC\";:PRINT \"SENT\":END",
                          "100 PRINT \"E\";ERR:END"}}},
                  "OPEN") >= 0);
    r.com(0).set_cts(false);
    press(r, usage('X').first);
    REQUIRE(until_row(r, "E 24", ms(2000)) >= 0);
    CHECK(screen(r).find("SENT") == std::string::npos);
}

// ON COM(n) (the manual's pp. 198-199; 7g's plan, G1d, question 2 "as recommended"): with COM(1) ON and its file
// open, a trap each time bytes come in, at the next statement (NEWSTT's poll: the receive count, EV_RXCNT, against
// its last), the routine reading what came. Guards a terminal program's ON COM handler never running. Seen failing
// with the resident poll's ORA COMARM left out (no trap ever) and with HPOLL's EVTRP left out.
TEST(on_com_traps_when_bytes_come_in)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 OPEN \"COM1:9600,N,8\" AS #1", "20 ON COM(1) GOSUB 100:COM(1) ON", "30 PRINT \"OPEN\"",
                          "40 GOTO 40", "100 N=N+1:A$=INPUT$(LOC(1),#1):PRINT \"QT\";N;A$:RETURN"}}},
                  "OPEN") >= 0);
    r.run(ms(100));
    CHECK(screen(r).find("QT") == std::string::npos); // nothing came: no trap
    r.com(0).send_paced("ab");
    REQUIRE(until_row(r, "QT 1 ab") >= 0);
    r.run(ms(100));
    r.com(0).send_paced("cd");
    REQUIRE(until_row(r, "QT 2 cd") >= 0);
}

// COM(n) STOP after ON (p. 198): no trap while stopped, but bytes that come are remembered, so COM(n) ON traps at once
// (from OFF, STOP turns nothing on: the source's STPTRP, as KEY(n) and the rest).
// COM(n) OFF: nothing remembered, so bytes that came while it was off make no trap at COM(n) ON (the count taken
// afresh as it goes from OFF to ON: CA_FRESH, review r1's R13), and the next bytes do. Guards a program's handler
// called for stale input, or never called for input it was waiting on. Seen failing with HPOLL's fresh test left
// out (a trap at ON after OFF).
TEST(com_stop_remembers_and_com_off_forgets)
{
    CcpRig r;
    REQUIRE(r.ok);
    std::map<std::string, std::vector<std::string>> progs;
    progs["S"] = {"10 OPEN \"COM1:9600,N,8\" AS #1", "20 ON COM(1) GOSUB 100:COM(1) ON:COM(1) STOP", "30 PRINT \"STOPPED\"",
                  "40 IF INKEY$=\"\" THEN 40", "50 COM(1) ON:PRINT \"QON\"", "60 GOTO 60",
                  "100 A$=INPUT$(LOC(1),#1):PRINT \"QT\";A$:RETURN"};
    progs["O"] = {"10 OPEN \"COM1:9600,N,8\" AS #1", "20 ON COM(1) GOSUB 100:COM(1) OFF", "30 PRINT \"OFF\"",
                  "40 IF INKEY$=\"\" THEN 40", "50 COM(1) ON:PRINT \"QON\"", "60 GOTO 60",
                  "100 A$=INPUT$(LOC(1),#1):PRINT \"QT\";A$:RETURN"};
    REQUIRE(start(r, "m:gwbasic m:s", progs, "STOPPED") >= 0);
    r.com(0).send_paced("xy");
    r.run(ms(200));
    CHECK(screen(r).find("QT") == std::string::npos);
    press(r, usage('X').first);
    REQUIRE(until_row(r, "QTxy") >= 0);
    const std::string s1 = screen(r);
    CHECK(s1.find("|QTxy|QON|") != std::string::npos); // at once: before the statement after COM(1) ON
    r.type_usb("\x03"); // ^C: the program stopped
    r.run(ms(300));
    keys(r, "CLS\r");
    keys(r, "RUN \"M:O\"\r");
    REQUIRE(until_row(r, "OFF") >= 0);
    r.com(0).send_paced("zz");
    r.run(ms(200));
    press(r, usage('X').first);
    REQUIRE(until_row(r, "QON") >= 0);
    r.run(ms(200));
    CHECK(screen(r).find("QT") == std::string::npos); // what came while off: forgotten
    r.com(0).send_paced("w");
    REQUIRE(until_row(r, "QTzzw") >= 0); // the next bytes trap; the routine reads all that waits
}

// The trap stops itself while its routine runs (p. 199: an automatic COM(n) STOP), and RETURN turns it on again:
// bytes that come during the routine trap again after its RETURN; bytes left unread, with none new, don't (the
// manual's "characters have come in": the edge, a recorded OO-1 reading, where the 1983 source's POLCM1 traps
// while any wait). Guards a handler that reads a line at a time being re-entered, or called forever for a byte it
// left. Seen failing with HPOLL comparing nothing (a trap each statement while bytes wait).
TEST(the_trap_stops_itself_and_return_turns_it_on)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 OPEN \"COM1:9600,N,8\" AS #1", "20 ON COM(1) GOSUB 100:COM(1) ON", "30 PRINT \"OPEN\"",
                          "40 GOTO 40", "100 N=N+1:PRINT \"QT\";N:T=TIMER:WHILE TIMER<T+.3:WEND:RETURN"}}},
                  "OPEN") >= 0);
    r.com(0).send_paced("a");
    REQUIRE(until_row(r, "QT 1") >= 0);
    r.com(0).send_paced("b"); // during the routine
    REQUIRE(until_row(r, "QT 2", ms(2000)) >= 0);
    r.run(ms(1500));
    CHECK(screen(r).find("QT 3") == std::string::npos); // "ab" unread, nothing new: no trap
}

// ON COM(1) with no file open on COM1 (the source's POLCM1 tests the DCB's FDB): bytes on the line make no trap; once
// the file is opened, the next bytes do. And COM(2)'s trap, with COM1's file open (so the poll looks) and none on
// COM2, takes nothing from COM2's line. Guards a trap routine reading a file that isn't open (Bad file number).
// Seen failing with HPOLL's open test left out.
TEST(on_com_needs_its_file_open)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 ON COM(1) GOSUB 100:COM(1) ON", "20 PRINT \"ARMED\"", "30 IF INKEY$=\"\" THEN 30",
                          "40 OPEN \"COM1:9600,N,8\" AS #1:PRINT \"OPEN\"", "50 GOTO 50",
                          "100 PRINT \"QT\";LOC(1):RETURN"}},
                   {"U", {"10 OPEN \"COM1:9600,N,8\" AS #1", "20 ON COM(2) GOSUB 100:COM(2) ON", "30 PRINT \"ARMED2\"",
                          "40 GOTO 40", "100 PRINT \"QU\":RETURN"}}},
                  "ARMED") >= 0);
    r.com(0).send_paced("pq");
    r.run(ms(300));
    CHECK(screen(r).find("QT") == std::string::npos);
    press(r, usage('X').first);
    REQUIRE(until_row(r, "OPEN") >= 0);
    r.run(ms(100));
    CHECK(screen(r).find("QT") == std::string::npos); // the OPEN's flush: nothing came since
    r.com(0).send_paced("r");
    REQUIRE(until_row(r, "QT 1") >= 0);
    // And with COM1's file open (so the poll looks), COM(2)'s trap on with no COM2 file: COM2's bytes make none.
    r.type_usb("\x03"); // ^C: the first program stopped
    r.run(ms(300));
    keys(r, "CLS\r");
    keys(r, "RUN \"M:U\"\r");
    REQUIRE(until_row(r, "ARMED2") >= 0);
    r.com(1).send_paced("s");
    r.run(ms(300));
    CHECK(screen(r).find("QU") == std::string::npos);
}

// Console mode's event area (7g's plan, question 2 "as recommended"; review r1, R6): with no screen of its own,
// GW-BASIC opens a 16-byte layout 1 area at EVAREA, so the receive counts and the ms run there too (OODOS's
// EV_LAYOUT 1, EV_SIZE 16). Guards ON COM silently never trapping in console mode. Seen failing with GXSTRT's
// console-mode FT_OPEN left out (EV_LAYOUT 0).
TEST(console_mode_opens_a_layout_1_event_area)
{
    CcpRig r;
    REQUIRE(r.ok);
    const std::map<std::string, uint16_t> lab = lbl_map("gwbasic.lbl");
    REQUIRE(lab.count("EVAREA") == 1 && lab.count("NEWSTT") == 1);
    r.scb(0x25, 0x40); // CON:'s output TTY alone: console mode
    const std::vector<uint8_t> com = file("GWBASIC.COM"), ovl = file("GWBASIC.OVL");
    r.put_m({{0, "GWBASIC COM", com}, {0, "GWBASIC OVL", ovl}});
    r.to("m:gwbasic", "Ok\r\n");
    // The area read as a statement starts (the program's windows then, not OODOS's while it waits for a key).
    const uint16_t ev = lab.at("EVAREA");
    std::vector<std::vector<uint8_t>> seen;
    r.watch = [&](uint16_t pc) {
        if (pc != lab.at("NEWSTT"))
            return;
        std::vector<uint8_t> a;
        for (uint16_t k = 0; k < 16; ++k)
            a.push_back(r.machine->bus().peek(static_cast<uint16_t>(ev + k)));
        seen.push_back(a);
    };
    r.to("FOR I=1 TO 3000:NEXT", "Ok\r\n");
    r.watch = nullptr;
    REQUIRE(seen.size() > 2);
    CHECK_EQ(seen.front()[0], 1);  // EV_LAYOUT
    CHECK_EQ(seen.front()[2], 16); // EV_SIZE
    CHECK(seen.front()[4] != seen.back()[4] || seen.front()[5] != seen.back()[5]); // EV_MS runs
}

// NEWSTT's cost with a COM file open and its trap armed, nothing coming (7g's plan, G1e; review r1, R1: the resident
// gate compares the counts with HSUM, no far call unless they move): the cycles from NEWSTT to NEWST1 over the core
// loop `I%=I%+1 : IF I%<n THEN 20`, n 1,000 and 3,000, the difference over the difference in visits, the interrupt
// handlers left out (gw_timing.h). The gate: 80 (the plan's). Guards a game that reads a modem by ON COM slowed by
// the poll. A record: the cost with one trap on and no COM file is test_gwbasic_stmts' (15-24).
TEST(newstt_with_a_com_trap_armed_is_timed)
{
    CcpRig r;
    REQUIRE(r.ok);
    const std::map<std::string, uint16_t> lab = lbl_map("gwbasic.lbl");
    REQUIRE(lab.count("NEWSTT") == 1 && lab.count("NEWST1") == 1);
    std::map<std::string, std::vector<std::string>> progs;
    for (const unsigned n : {1000u, 3000u})
        progs["N" + std::to_string(n)] = {"10 OPEN \"COM1:9600,N,8\" AS #1:ON COM(1) GOSUB 100:COM(1) ON",
                                          "20 I%=I%+1 : IF I%<" + std::to_string(n) + " THEN 20",
                                          "30 PRINT \"QDONE\":END", "100 RETURN"};
    REQUIRE(start(r, "m:gwbasic", progs) >= 0);
    auto polled = [&](unsigned n) {
        uint64_t cycles = 0, from = 0;
        unsigned visits = 0;
        bool in = false;
        gw_timing::LeftOut left(r, false);
        r.watch = [&](uint16_t pc) {
            if (left.inside(pc, in))
                return;
            if (pc == lab.at("NEWSTT"))
            {
                from = r.cpu->cycles();
                left.out = 0;
                in = true;
            }
            else if (pc == lab.at("NEWST1") && in)
            {
                in = false;
                cycles += r.cpu->cycles() - from - left.out;
                ++visits;
            }
        };
        keys(r, "CLS\r");
        keys(r, "RUN \"M:N" + std::to_string(n) + "\"\r");
        CHECK(until_row(r, "QDONE", ms(20000)) >= 0);
        r.watch = nullptr;
        return std::make_pair(cycles, visits);
    };
    const auto a = polled(1000), b = polled(3000);
    REQUIRE(b.second > a.second);
    const double each = static_cast<double>(b.first - a.first) / (b.second - a.second);
    std::printf("  NEWSTT with a COM file open and ON COM(1) armed, nothing coming: %.2f cycles a statement (the gate "
                "80)\n",
                each);
    CHECK(each <= 80);
}

// ^C in an OPEN's wait for its lines (7g's review r1, R3): the break leaves no file open, so no CLOSE puts back what
// the OPEN set; SYSTEM does (P7's COMRST, from SNDINI): CON:'s vectors and the line as before the OPEN, for the CCP.
// Guards the console's terminal left with no input after a program broken off at a dead modem. Seen failing with
// SNDINI's COMRST left out.
TEST(a_break_in_the_open_s_wait_is_put_back_at_system)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic", {{"T", {"10 PRINT \"QGO\"", "20 OPEN \"COM1:9600,N,8,1,CS10000\" AS #1",
                                          "30 PRINT \"OPEN\""}}}) >= 0);
    const uint16_t in = scb_word(r, 0x22), out = scb_word(r, 0x24);
    const unsigned d0 = div(r);
    r.com(0).set_cts(false);
    keys(r, "RUN \"M:T\"\r");
    REQUIRE(until_row(r, "QGO") >= 0);
    r.run(ms(300));
    CHECK_EQ(scb_word(r, 0x22), CRT); // the wait: TTY out, the line set
    CHECK_EQ(div(r), 12u);
    r.type_usb("\x03");
    REQUIRE(until_row(r, "Break") >= 0);
    r.com(0).set_cts(true);
    keys(r, "SYSTEM\r");
    r.run(ms(500));
    CHECK_EQ(scb_word(r, 0x22), in);
    CHECK_EQ(scb_word(r, 0x24), out);
    CHECK_EQ(div(r), d0);
}

// COM2 (7g's G1c, the owner's word of 2026-11-30): the serial card's second port, a file of its own beside COM1's:
// its own line (1200 7-E-1: divisor 96, LCR $1A, COM1's left as it was), its own ring (LOC counts COM2's bytes
// alone), CON: untouched (TTY2 isn't in it), and its line put back at CLOSE. Each unit's DCB in turn at CM1DCB's
// place (GCMDCB). Guards a program reading a modem on COM2 and a printer on COM1 getting each other's bytes or
// settings. Seen failing with COM2's DVPTR entry 0 again (Device unavailable).
TEST(com2_is_a_second_port)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 OPEN \"COM2:1200,E,7\" AS #2:PRINT \"QOPEN2\"", "20 IF INKEY$=\"\" THEN 20",
                          "30 PRINT \"QL\";LOC(2)", "40 OPEN \"COM1:9600,N,8\" AS #1:PRINT \"QB\"",
                          "50 IF INKEY$=\"\" THEN 50",
                          "60 PRINT \"QC\";INPUT$(LOC(1),#1);\"/\";INPUT$(LOC(2),#2):CLOSE:PRINT \"QEND\""}}},
                  "QOPEN2") >= 0);
    CHECK_EQ(div(r, 1), 96u);
    CHECK_EQ(fmt(r, 1), 0x1Au);
    CHECK_EQ(div(r, 0), 6u); // COM1: TTY's, untouched
    CHECK_EQ(scb_word(r, 0x22), CRT | TTY);
    CHECK_EQ(scb_word(r, 0x24), CRT | TTY);
    r.com(1).send_paced("abc");
    r.run(ms(60));
    press(r, usage('X').first);
    REQUIRE(until_row(r, "QL") >= 0);
    CHECK(screen(r).find("|QL 3|") != std::string::npos);
    REQUIRE(until_row(r, "QB") >= 0);
    CHECK_EQ(div(r, 0), 12u);
    CHECK_EQ(div(r, 1), 96u);
    r.com(0).send_paced("pq");
    r.com(1).send_paced("r");
    r.run(ms(60));
    press(r, usage('X').first);
    REQUIRE(until_row(r, "QEND") >= 0);
    if (screen(r).find("|QCpq/abcr|") == std::string::npos)
        std::printf("  %s\n", screen(r).c_str());
    CHECK(screen(r).find("|QCpq/abcr|") != std::string::npos);
    CHECK_EQ(div(r, 1), 6u); // TTY2's line back (19,200)
    CHECK_EQ(div(r, 0), 6u);
}

// ON COM(2) (p. 198, n 1 or 2): COM2's trap, event COMOFF + 1, from COM2's receive count (EV_RXCNT2, the area's +14);
// with both files open and both traps on, bytes on COM2 call COM(2)'s routine alone, and bytes on COM1 COM(1)'s.
// Guards a two-line program's handlers swapped or one never called. Seen failing with HPOLL looking at COM1 alone.
TEST(com2_traps_on_plus_14)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 OPEN \"COM1:9600,N,8\" AS #1:OPEN \"COM2:9600,N,8\" AS #2",
                          "20 ON COM(1) GOSUB 100:ON COM(2) GOSUB 200:COM(1) ON:COM(2) ON", "30 PRINT \"OPEN\"",
                          "40 GOTO 40", "100 PRINT \"QA\";INPUT$(LOC(1),#1):RETURN",
                          "200 PRINT \"QB\";INPUT$(LOC(2),#2):RETURN"}}},
                  "OPEN") >= 0);
    r.com(1).send_paced("two");
    REQUIRE(until_row(r, "QBtwo") >= 0);
    CHECK(screen(r).find("QA") == std::string::npos);
    r.com(0).send_paced("one");
    REQUIRE(until_row(r, "QAone") >= 0);
}

namespace
{
    /// GW-BASIC started in console mode (CON:'s output TTY alone, test_gwbasic_files' way), the program's lines typed.
    void console(CcpRig &r, const std::vector<std::string> &lines)
    {
        const std::vector<uint8_t> com = file("GWBASIC.COM"), ovl = file("GWBASIC.OVL");
        r.put_m({{0, "GWBASIC COM", com}, {0, "GWBASIC OVL", ovl}});
        r.scb(0x25, 0x40);
        r.to("m:gwbasic", "Ok\r\n");
        for (const std::string &l : lines)
            r.type(l + "\r");
    }
} // namespace

// ON COM in console mode (7g's plan, question 2 "as recommended"; review r1, R6): there GW-BASIC opens a layout 1
// event area, so COM2's count runs and ON COM(2) traps (COM1, the rig's terminal, can't be opened there). Guards
// ON COM silently never trapping without GW-BASIC's own screen. Seen failing with GXSTRT's console-mode area left out.
TEST(on_com_in_console_mode)
{
    CcpRig r;
    REQUIRE(r.ok);
    console(r, {"10 OPEN \"COM2:9600,N,8\" AS #2:ON COM(2) GOSUB 100:COM(2) ON", "20 PRINT \"QGO\"",
                "30 IF N=0 THEN 30", "40 PRINT \"QEND\":END", "100 N=1:PRINT \"QT\";INPUT$(LOC(2),#2):RETURN"});
    const size_t from = r.out.size();
    r.type("RUN\r");
    REQUIRE(r.until("QGO", ms(3000), from));
    r.com(1).send_paced("hi");
    CHECK(r.until("QEND", ms(3000), from));
    CHECK(r.out.find("QThi", from) != std::string::npos);
}

// CS, DS and CD in console mode (review r1, R6), on COM2: CS1000 with CTS low times out after about a second (the ms
// by function 80's FT_COUNT there), then Device timeout; and the port's line is put back. Guards a console-mode program
// hanging on a dead modem. Seen failing with WAITLN's timeout left out.
TEST(cs_ds_and_cd_time_out_in_console_mode)
{
    CcpRig r;
    REQUIRE(r.ok);
    console(r, {"10 ON ERROR GOTO 100", "20 PRINT \"QGO\"", "30 OPEN \"COM2:9600,N,8\" AS #2:PRINT \"QOPEN\":END",
                "100 PRINT \"QE\";ERR:END"});
    const unsigned d0 = div(r, 1);
    r.com(1).set_cts(false);
    const size_t from = r.out.size();
    r.type("RUN\r");
    REQUIRE(r.until("QGO", ms(3000), from));
    const uint64_t at = r.cpu->cycles();
    const bool to = r.until("QE 24", ms(3000), from);
    if (!to)
        std::printf("  printed: '%s'\n", vis(r.out.substr(from)).c_str());
    REQUIRE(to);
    const double took = static_cast<double>(r.cpu->cycles() - at) / static_cast<double>(ms(1));
    std::printf("  console mode, COM2 CS1000 with CTS low: Device timeout after %.0f ms\n", took);
    CHECK(took >= 950);
    CHECK(took <= 1300);
    CHECK_EQ(div(r, 1), d0);
    r.com(1).set_cts(true);
    r.com(1).set_dcd(false);
    const size_t f2 = r.out.size();
    r.type("30 OPEN \"COM2:9600,N,8,1,CD5\" AS #2:PRINT \"QOPEN\":END\r");
    r.type("RUN\r");
    CHECK(r.until("QE 24", ms(3000), f2));
}

// COM's costs (7g's plan, G1e: records, no gate): a byte read, P4's COMSIN from its entry to its return (INPUT$(1,#1)
// of a byte already in the ring: the far call to P7's RECCOM, function 85's SR_READ, the status every 16th byte); a
// byte written, P4's CMROUT likewise (the far call to SNDCOM: with CS0 and DS0 SR_WRITE alone, with the defaults
// SR_STATUS first for the watched lines); and a trap's request, the home block's HPOLL from its entry to its return
// as a byte comes in with ON COM(1) armed (its far call to P3's EVTRP). Each less the interrupt handlers inside it
// (gw_timing.h), each block in W3 checked by its jump table.
TEST(com_costs_are_recorded)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic",
                  {{"IN", {"10 OPEN \"COM1:19200,N,8\" AS #1:PRINT \"QWAIT\"", "20 IF LOC(1)<64 THEN 20",
                           "30 FOR I=1 TO 64:A$=INPUT$(1,#1):NEXT:PRINT \"QDONE\":CLOSE"}},
                   {"OUT0", {"10 OPEN \"COM1:19200,N,8,1,CS0,DS0\" AS #1:PRINT #1,\"ABCDEFGHIJ\";:PRINT \"QDONE\":CLOSE"}},
                   {"OUT", {"10 OPEN \"COM1:19200,N,8\" AS #1:PRINT #1,\"ABCDEFGHIJ\";:PRINT \"QDONE\":CLOSE"}},
                   {"TRAP", {"10 OPEN \"COM1:19200,N,8\" AS #1:ON COM(1) GOSUB 100:COM(1) ON:PRINT \"QWAIT\"",
                             "20 IF N<8 THEN 20", "30 PRINT \"QDONE\":CLOSE:END",
                             "100 N=N+1:A$=INPUT$(LOC(1),#1):RETURN"}}}) >= 0);
    const std::map<std::string, uint16_t> p4 = lbl_map("p4.lbl"), p8 = lbl_map("p8.lbl");
    const std::vector<uint8_t> i4 = file("p4.bin"), i8 = file("p8.bin");
    auto holds = [&](const std::vector<uint8_t> &img) {
        for (uint16_t a = 4; a < 28; ++a)
            if (r.machine->bus().peek(static_cast<uint16_t>(0xC800 + a)) != img[a])
                return false;
        return true;
    };
    // The spans of routine `at` (in the block `img`), less the interrupts inside: their mean, over `name`'s run.
    auto spans = [&](const std::string &name, uint16_t at, const std::vector<uint8_t> &img,
                     const std::function<void()> &feed) {
        gw_timing::LeftOut left(r, false);
        bool in = false;
        uint16_t ret = 0;
        uint8_t s0 = 0;
        uint64_t from = 0, sum = 0;
        unsigned n = 0;
        r.watch = [&](uint16_t pc) {
            if (left.inside(pc, in))
                return;
            const uint8_t sp = r.cpu->regs().s;
            if (!in && pc == at && holds(img))
            {
                ret = static_cast<uint16_t>((r.machine->bus().peek(static_cast<uint16_t>(0x101 + sp)) |
                                             r.machine->bus().peek(static_cast<uint16_t>(0x102 + sp)) << 8) + 1);
                s0 = sp;
                from = r.cpu->cycles();
                left.out = 0;
                in = true;
            }
            else if (in && pc == ret && sp == static_cast<uint8_t>(s0 + 2))
            {
                in = false;
                sum += r.cpu->cycles() - from - left.out;
                ++n;
            }
        };
        keys(r, "CLS\r");
        keys(r, "RUN \"M:" + name + "\"\r");
        if (feed)
            feed();
        CHECK(until_row(r, "QDONE", ms(20000)) >= 0);
        r.watch = nullptr;
        return n ? static_cast<double>(sum) / n : 0.0;
    };
    const double in = spans("IN", p4.at("COMSIN"), i4, [&] {
        REQUIRE(until_row(r, "QWAIT") >= 0);
        r.com(0).send_paced(std::string(64, 'k'));
    });
    const double out0 = spans("OUT0", p4.at("CMROUT"), i4, {});
    const double out = spans("OUT", p4.at("CMROUT"), i4, {});
    const double trap = spans("TRAP", p8.at("HPOLL"), i8, [&] {
        REQUIRE(until_row(r, "QWAIT") >= 0);
        for (int k = 0; k < 8; ++k)
        {
            r.com(0).send_paced("t");
            r.run(ms(30));
        }
    });
    std::printf("  a COM byte read (COMSIN): %.0f cycles; written (CMROUT): %.0f with CS0 DS0, %.0f with CS and DS "
                "watched; HPOLL with a byte come in (the trap's request): %.0f\n",
                in, out0, out, trap);
    CHECK(in > 0);
    CHECK(out0 > 0);
    CHECK(out > 0);
    CHECK(trap > 0);
}

// Review A1: the poll's sum is a plain one, mod 256, so COM1's count going from 255 to 0 changes it like any other
// byte: COM1's count brought to 255 (bytes sent while the program waits, before its OPEN, which flushes them), then
// ON COM(1) armed and one byte sent: the trap comes (with a carry between the sum's adds, 255 and 0 summed alike, so
// it didn't). Guards a request and a one-byte reply hanging at every 256th byte. Seen failing with the CLC between
// the adds left out (in the resident gate and HPOLL alike).
TEST(com1_s_count_from_255_to_0_traps)
{
    CcpRig r;
    REQUIRE(r.ok);
    const std::map<std::string, uint16_t> lab = lbl_map("gwbasic.lbl");
    REQUIRE(lab.count("EVAREA") == 1 && lab.count("NEWSTT") == 1);
    REQUIRE(start(r, "m:gwbasic", {{"T", {"10 PRINT \"QW\":T=TIMER:WHILE TIMER<T+1.5:WEND",
                                          "20 OPEN \"COM1:19200,N,8\" AS #1:ON COM(1) GOSUB 100:COM(1) ON:PRINT \"QA\"",
                                          "30 GOTO 30", "100 PRINT \"QT\";LOC(1):RETURN"}}}) >= 0);
    int count = -1;
    r.watch = [&](uint16_t pc) {
        if (pc == lab.at("NEWSTT"))
            count = r.machine->bus().peek(static_cast<uint16_t>(lab.at("EVAREA") + 13));
    };
    keys(r, "RUN \"M:T\"\r");
    REQUIRE(until_row(r, "QW") >= 0);
    r.run(ms(20));
    REQUIRE(count >= 0);
    r.com(0).send_paced(std::string(static_cast<size_t>((255 - count) & 0xFF), 'z'));
    r.run(ms(400));
    CHECK_EQ(count, 255);
    r.watch = nullptr;
    REQUIRE(until_row(r, "QA", ms(3000)) >= 0);
    r.run(ms(100));
    CHECK(screen(r).find("QT") == std::string::npos);
    r.com(0).send_paced("!");
    CHECK(until_row(r, "QT 1", ms(1000)) >= 0);
}

// Review A2: CLOSE makes the next poll look (COMARM's look bit), as OPEN and COM(n) ON do. COM1 and COM2 (ASC) open,
// ON COM(1) armed; CLOSE #2 waits for COM2's CTS to send its ^Z (CS1000: a second, the timeout ignored as the
// source's COMCLS ignores it), and two bytes come in on COM1 meanwhile: COMARM's sum falls by COM2's open bit (2) in
// the same statement as COM1's count rises by 2, so without the look the sum would be as it was and the trap would
// wait for COM1's next byte. Guards a request's reply lost while another port closes. Seen failing with COMCLS's
// look bit left out.
TEST(close_makes_the_poll_look)
{
    CcpRig r;
    REQUIRE(r.ok);
    REQUIRE(start(r, "m:gwbasic m:t",
                  {{"T", {"10 OPEN \"COM1:9600,N,8\" AS #1:OPEN \"COM2:9600,N,8,1,ASC\" AS #2",
                          "20 ON COM(1) GOSUB 100:COM(1) ON:PRINT \"QA\"", "30 IF INKEY$=\"\" THEN 30",
                          "40 CLOSE #2", "45 PRINT \"QC\"", "50 GOTO 50", "100 PRINT \"QT\";LOC(1):RETURN"}}},
                  "QA") >= 0);
    r.com(1).set_cts(false);
    press(r, usage('X').first);
    r.run(ms(100)); // CLOSE #2 waiting on COM2's CTS
    CHECK(screen(r).find("QC") == std::string::npos);
    r.com(0).send_paced("xy");
    REQUIRE(until_row(r, "QC", ms(2000)) >= 0);
    CHECK(until_row(r, "QT 2", ms(500)) >= 0);
}

// Review A3: COM2's device, TTY2 (a vector's bit 12), comes out of CON: while COM2's file is open, as COM1's TTY does,
// and goes back at CLOSE and at a failed OPEN's put-back (CS1000 with CTS low: Device timeout), COM1's line untouched
// throughout. With TTY2 all CON:'s input has, OPEN "COM2:" is Device unavailable and sets nothing. Guards a console
// on COM2 (DEVICE CON:=CRT,TTY2) reprogrammed to 300 7-E-1 and its keys eaten by the console's reads, and a console
// left with no input. Seen failing with INICOM's device-out step left out (TTY2 stayed in CON:) and with its check
// left out (CON: left with no input).
TEST(com2_takes_tty2_out_of_con_and_close_puts_it_back)
{
    CcpRig r;
    REQUIRE(r.ok);
    constexpr uint16_t TTY2 = 0x1000;
    std::map<std::string, std::vector<std::string>> progs;
    progs["T"] = {"10 OPEN \"COM2:\" AS #2:PRINT \"QOPEN\"", "20 IF INKEY$=\"\" THEN 20", "30 CLOSE:PRINT \"QCLOSED\""};
    progs["F"] = {"10 ON ERROR GOTO 100", "20 OPEN \"COM2:9600,N,8\" AS #2:PRINT \"QOPEN\":END",
                  "100 PRINT \"QE\";ERR:END"};
    REQUIRE(start(r, "m:gwbasic", progs) >= 0);
    r.scb(0x23, 0xD0); // CON:'s input and output: CRT, TTY and TTY2 (GW-BASIC reads the USB keyboard here)
    r.scb(0x25, 0xD0);
    const unsigned d0 = div(r, 0);
    keys(r, "RUN \"M:T\"\r");
    REQUIRE(until_row(r, "QOPEN") >= 0);
    CHECK_EQ(scb_word(r, 0x22), CRT | TTY);
    CHECK_EQ(scb_word(r, 0x24), CRT | TTY);
    CHECK_EQ(div(r, 1), 384u);
    CHECK_EQ(div(r, 0), d0);
    press(r, usage('X').first);
    REQUIRE(until_row(r, "QCLOSED") >= 0);
    CHECK_EQ(scb_word(r, 0x22), CRT | TTY | TTY2);
    CHECK_EQ(scb_word(r, 0x24), CRT | TTY | TTY2);
    r.com(1).set_cts(false);
    keys(r, "CLS\r");
    keys(r, "RUN \"M:F\"\r");
    REQUIRE(until_row(r, "QE 24", ms(3000)) >= 0);
    CHECK_EQ(scb_word(r, 0x22), CRT | TTY | TTY2); // the timeout's put-back
    CHECK_EQ(scb_word(r, 0x24), CRT | TTY | TTY2);
    r.com(1).set_cts(true);
    r.scb(0x22, 0x00); // CON:'s input TTY2 alone: no device left without it
    r.scb(0x23, 0x10);
    const unsigned d1 = div(r, 1);
    keys(r, "CLS\r");
    keys(r, "RUN \"M:F\"\r");
    REQUIRE(until_row(r, "QE", ms(3000)) >= 0);
    CHECK(screen(r).find("QE 68") != std::string::npos);
    CHECK_EQ(scb_word(r, 0x22), TTY2); // nothing set
    CHECK_EQ(div(r, 1), d1);
}

int main()
{
    return run_all();
}
