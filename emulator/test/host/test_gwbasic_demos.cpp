/**
 * @file test_gwbasic_demos.cpp
 * @brief GW-BASIC on OODOS 1.0's demo card (hw/oodos.md, "The plan, phase 7": 7g's G4): the committed demo card
 *        (sd/demo.sparse) with what `oodos/tools/make_card.sh --gwbasic` adds put on its A: here, and every program
 *        that card carries run from it.
 * @copyright Copyright (c) 2024-2026 Jefferson J. Hunt (MIT)
 *
 * The committed demo card stays as it is until phase 5 switches it (7g's review r1, R7; the owner's answer 7: held
 * from the site), so this suite builds the 1.0 card on the fly: the demo card's A: gains, in user 0 and before OODOS
 * logs A: in, GWBASIC.COM and GWBASIC.OVL (the build tree's), LICENSE.TXT (oodos/gwbasic/LICENSE) and each of
 * basic/'s programs, as make_card.sh writes them (text CR LF with ^Z to its last record's end, the typographic quotes
 * and the ellipsis made ASCII, a name past 8 letters cut to 8). Then OODOS boots, GW-BASIC runs from A: and each
 * program is RUN from A: by its name, as a visitor would. "The card never ships a program the tests don't run"
 * (hw/oodos.md): basic/lifegfx.bas and fractalgfx.bas are test_gwbasic_gfx's; the rest are here:
 *
 * - the text programs (ADDBIG, CPI, FIB, FRACTAL, INTEREST, MONTEPI, PI, SUPERFIB) in console mode, each against
 *   PC-BASIC's output for the same program and the same typed lines (gwbasic_demos/NAME.out and NAME.in, by
 *   oodos/gwbasic/tools/oracle.sh, as gwbasic/'s are);
 * - LIFE on GW-BASIC's own screen, its two gliders;
 * - the two demos written for the card: TUNE (PLAY: its notes as the card gets them) and SUNSET13 (SCREEN 13: its
 *   pixels against the program's own arithmetic).
 */

#include "harness.h"
#include "oodos_rig.h"
#include "fat_volume.h"

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <functional>
#include <map>
#include <set>
#include <string>
#include <vector>

using namespace ooe::test;
using namespace ooe::emu;
using namespace oodos_rig;
using namespace oodos_rig::ccp;

namespace
{
    const std::string BUILD = std::getenv("GWBASIC_BUILD") ? std::getenv("GWBASIC_BUILD") : EMU_GWBASIC_BUILD;
    const std::string BASIC = EMU_BASIC_DIR, EXPECT = EMU_GWBASIC_DEMOS;

    std::vector<uint8_t> slurp(const std::string &path)
    {
        std::ifstream f(path, std::ios::binary);
        return {std::istreambuf_iterator<char>(f), std::istreambuf_iterator<char>()};
    }
    std::string text(const std::string &path)
    {
        const std::vector<uint8_t> b = slurp(path);
        return std::string(b.begin(), b.end());
    }

    /// A text file as make_card.sh --gwbasic writes it on the card: the typographic quotes (U+2018, U+2019,
    /// U+201C, U+201D) and the ellipsis (U+2026) made ASCII, each line ended CR LF, ^Z to its last record's end
    /// (a whole record of them after a text that fills its last: text.py's rule).
    std::vector<uint8_t> card_text(const std::string &path)
    {
        std::string t = text(path);
        const std::pair<const char *, const char *> subs[] = {
            {"\xE2\x80\x98", "'"}, {"\xE2\x80\x99", "'"}, {"\xE2\x80\x9C", "\""}, {"\xE2\x80\x9D", "\""}, {"\xE2\x80\xA6", "..."}};
        for (const auto &[from, to] : subs)
            for (size_t at; (at = t.find(from)) != std::string::npos;)
                t.replace(at, std::strlen(from), to);
        std::vector<uint8_t> out;
        for (const char c : t)
        {
            CHECK(static_cast<unsigned char>(c) < 0x80);
            if (c == '\r')
                continue;
            if (c == '\n')
                out.push_back('\r');
            out.push_back(static_cast<uint8_t>(c));
        }
        out.insert(out.end(), RECORD - out.size() % RECORD, 0x1A);
        return out;
    }

    /// basic/'s programs, their names on the card (upper case, cut to 8: FRACTALGFX is FRACTALG) to their paths.
    std::map<std::string, std::string> programs()
    {
        std::map<std::string, std::string> out;
        for (const auto &e : std::filesystem::directory_iterator(BASIC))
            if (e.path().extension() == ".bas")
            {
                std::string n = e.path().stem().string();
                for (char &c : n)
                    c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
                n.resize(std::min<size_t>(n.size(), 8));
                CHECK(out.count(n) == 0);
                out[n] = e.path().string();
            }
        return out;
    }
    std::string name83(std::string n, const std::string &ext)
    {
        n.resize(8, ' ');
        return n + ext;
    }

    /// What make_card.sh --gwbasic puts on the demo card's A:, in user 0: (8 + 3 name, bytes).
    std::vector<std::pair<std::string, std::vector<uint8_t>>> card_files()
    {
        std::vector<std::pair<std::string, std::vector<uint8_t>>> f = {
            {"GWBASIC COM", slurp(BUILD + "/GWBASIC.COM")},
            {"GWBASIC OVL", slurp(BUILD + "/GWBASIC.OVL")},
            {"LICENSE TXT", card_text(EMU_GWBASIC_SRC "/LICENSE")}};
        for (const auto &[n, path] : programs())
            f.push_back({name83(n, "BAS"), card_text(path)});
        for (const auto &[n, d] : f)
            CHECK(!d.empty());
        return f;
    }

    /// Files into A:'s directory and blocks (unit 1, the demo card's oodos-8m A.IMG: 1,024 entries, 4 KB blocks,
    /// every fourth entry the date stamps'), behind OODOS's back before it logs A: in: each from the first block
    /// past every block an entry names, in entries of 8 blocks (EXM 1), as cpmcp writes them.
    void put_a(Rig &r, const std::vector<std::pair<std::string, std::vector<uint8_t>>> &files)
    {
        constexpr unsigned ENTRIES = 1024, BLS = 4096, PER = BLS / RECORD;
        std::vector<uint8_t> dir;
        for (uint32_t s = 0; s < ENTRIES * 32 / SECTOR; ++s)
        {
            const std::vector<uint8_t> sec = r.read_unit(1, s);
            dir.insert(dir.end(), sec.begin(), sec.end());
        }
        unsigned next = ENTRIES * 32 / BLS;
        for (unsigned e = 0; e < ENTRIES; ++e)
            if (dir[e * 32] < 16)
                for (unsigned k = 0; k < 8; ++k)
                    next = std::max(next, (dir[e * 32 + 16 + 2 * k] | dir[e * 32 + 17 + 2 * k] << 8) + 1u);
        unsigned e = 0;
        for (const auto &[name, data] : files)
        {
            const unsigned records = static_cast<unsigned>((data.size() + RECORD - 1) / RECORD);
            const unsigned blocks = (records + PER - 1) / PER;
            for (unsigned first = 0; first < blocks; first += 8)
            {
                while (dir[e * 32] != 0xE5 || e % 4 == 3)
                    ++e;
                REQUIRE(e < ENTRIES);
                uint8_t *d = &dir[e * 32];
                std::fill(d, d + 32, 0);
                std::memcpy(d + 1, name.data(), 11);
                const unsigned here = std::min(records - first * PER, 8 * PER);
                const unsigned ext = first * BLS / 16384 + (here - 1) / 128;
                d[12] = static_cast<uint8_t>(ext & 0x1F);
                d[14] = static_cast<uint8_t>(ext >> 5);
                d[15] = static_cast<uint8_t>(here - (here - 1) / 128 * 128);
                for (unsigned k = 0; k < 8 && first + k < blocks; ++k)
                {
                    d[16 + 2 * k] = static_cast<uint8_t>(next + first + k);
                    d[17 + 2 * k] = static_cast<uint8_t>((next + first + k) >> 8);
                }
                ++e;
            }
            std::vector<uint8_t> body = data;
            body.resize(size_t{records} * RECORD, 0x1A);
            unit_write(r, 1, next * (BLS / SECTOR), body);
            next += blocks;
        }
        unit_write(r, 1, 0, dir);
    }

    /// The 1.0 demo card, built on the fly: sd/demo.sparse, A: and B: mounted, the files above put on A:, OODOS
    /// booted to A>.
    struct DemoRig : Rig
    {
        DemoRig() : Rig(sd_image("demo.sparse"))
        {
            if (!ok)
                return;
            ok = mount(1, "/OODOS/A.IMG") == 0 && mount(2, "/OODOS/B.IMG") == 0;
            set_time(2026, 10, 30, 12, 0, 0);
            if (ok)
                put_a(*this, card_files());
            ok = ok && boot();
        }
        /// Type `line` and wait for `end` after its echo. @return all from the echo on
        std::string to(const std::string &line, const std::string &end, uint64_t budget = ms(8000))
        {
            const size_t from = out.size();
            type(line + "\r");
            if (!until(end, budget, from + line.size()))
            {
                std::printf("  '%s': never saw '%s' in '%s'\n", line.c_str(), vis(end).c_str(), vis(out.substr(from)).c_str());
                return {};
            }
            return out.substr(from);
        }
    };

    /// GW-BASIC's labels (gwbasic.lbl).
    std::map<std::string, uint16_t> lbl_map()
    {
        std::map<std::string, uint16_t> out;
        std::ifstream f(BUILD + "/gwbasic.lbl");
        std::string al, addr, name;
        while (f >> al >> addr >> name)
            if (al == "al" && name.size() > 1 && name[0] == '.')
                out[name.substr(1)] = static_cast<uint16_t>(std::stoul(addr, nullptr, 16));
        return out;
    }

    /// GW-BASIC run from A: in console mode (CON:'s output TTY alone, 7a's): its first Ok.
    bool start_console(DemoRig &r)
    {
        r.poke(SCB_PHYS + 0x25, 0x40);
        return !r.to("GWBASIC", "Ok\r\n", ms(20000)).empty();
    }

    /// RUN "NAME" in console mode, NAME.in's lines (each ended by a CR) typed as GW-BASIC waits for a line (its
    /// SINLIN at INLIN0); what it printed from RUN's echo to READY's Ok, both left out.
    std::string run_typed(DemoRig &r, const std::string &name, uint16_t inlin0, uint64_t budget = ms(120000))
    {
        std::vector<std::string> in;
        std::string l;
        for (const char c : text(EXPECT + "/" + name + ".in"))
            if (c == '\r')
            {
                in.push_back(l);
                l.clear();
            }
            else
                l += c;
        bool waiting = false;
        r.watch = [&](uint16_t pc) {
            if (pc == inlin0)
                waiting = true;
        };
        std::string upper = name;
        for (char &c : upper)
            c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
        const std::string run = "RUN \"" + upper + "\"";
        const size_t from = r.out.size();
        r.type(run + "\r");
        for (size_t next = 0;;)
        {
            const uint64_t end = r.cpu->cycles() + budget;
            while (!waiting && r.cpu->cycles() < end)
                r.run(10'000);
            if (!waiting || next == in.size())
                break;
            waiting = false;
            r.type(in[next++] + "\r");
        }
        r.watch = nullptr;
        const std::string o = r.out.substr(from);
        const size_t skip = run.size() + 2;
        if (o.size() < skip + 4 || o.compare(o.size() - 4, 4, "Ok\r\n") != 0)
            return "<" + o + ">";
        return o.substr(skip, o.size() - skip - 4);
    }

    /// gwbasic_demos/NAME.out, PC-BASIC's, its "not typed" marks ($FF) left out; or, where the 1983 source and
    /// PC-BASIC differ, NAME.differ, what the port must print (its first line "# why"), as gwbasic/'s.
    std::string oracle(const std::string &name)
    {
        std::ifstream differ(EXPECT + "/" + name + ".differ");
        if (differ)
        {
            std::string line, out;
            std::getline(differ, line);
            CHECK(line.rfind("# ", 0) == 0);
            while (std::getline(differ, line))
                out += line + "\r\n";
            return out;
        }
        std::string out;
        for (const char c : text(EXPECT + "/" + name + ".out"))
            if (static_cast<unsigned char>(c) != 0xFF)
                out += c;
        return out;
    }

    // ---- GW-BASIC's own screen: the video card's layers, the USB keyboard -----------------------------------

    constexpr uint16_t CTRL = 0xC480, L0 = 0xC490, L1 = 0xC4A0, L_CONFIG = 0, L_MAP = 1;
    constexpr uint8_t O_SOUND = 82, SN_MUSIC = 24; ///< function 82, and its operation for a note block
    uint8_t reg(Rig &r, uint16_t a) { return r.machine->bus().peek(a); }
    uint16_t reg16(Rig &r, uint16_t a) { return static_cast<uint16_t>(reg(r, a) | reg(r, a + 1) << 8); }
    uint8_t card(Rig &r, uint32_t a) { return r.machine->video_card()->card_peek(a); }
    /// The layer the text shows on: 1 when CTRL shows layer 1 (a graphics mode's overlay), else 0.
    uint16_t text_layer(Rig &r) { return (reg(r, CTRL) & 0x04) ? L1 : L0; }
    unsigned columns(Rig &r) { return (reg(r, text_layer(r) + L_CONFIG) & 7) == 1 ? 40 : 80; }
    /// Row `row` (from 0) of the text, its trailing blanks dropped.
    std::string line(Rig &r, unsigned row)
    {
        const uint32_t base = reg16(r, text_layer(r) + L_MAP) * 256u;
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
    int until_row(Rig &r, const std::string &want, uint64_t budget = ms(4000))
    {
        const uint64_t end = r.cpu->cycles() + budget;
        while (r.cpu->cycles() < end)
        {
            for (unsigned i = 0; i < 30; ++i)
                if (line(r, i).find(want) != std::string::npos)
                    return static_cast<int>(i);
            r.run(ms(10));
        }
        std::printf("  never saw '%s' on the screen\n", want.c_str());
        return -1;
    }
    /// SCREEN 13's pixel (layer 0, type 6: a byte a pixel, rows of 1,024).
    int pixel13(Rig &r, unsigned x, unsigned y)
    {
        if ((reg(r, L0 + L_CONFIG) & 7) != 6)
            return -1;
        return card(r, reg16(r, L0 + L_MAP) * 256u + y * 1024 + x);
    }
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
    void press(Rig &r, uint8_t use, uint8_t mod = 0)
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
    void keys(Rig &r, const std::string &s)
    {
        for (const char ch : s)
        {
            const auto [u, shift] = usage(ch);
            REQUIRE(u != 0);
            press(r, u, shift ? 0xE1 : 0);
        }
    }
    /// GW-BASIC run from A: on its own screen (typed at A> on the serial line): its first Ok.
    bool start_screen(DemoRig &r)
    {
        r.type("GWBASIC\r");
        return until_row(r, "Ok", ms(20000)) >= 0;
    }
} // namespace

namespace
{
    /// A sparse dump (sd_images.h's format) at `path`: the image's bytes, empty if missing or malformed.
    std::vector<uint8_t> sparse_at(const std::string &path)
    {
        std::ifstream in(path);
        std::string magic, word;
        uint64_t sectors = 0;
        std::getline(in, magic);
        in >> word >> sectors;
        if (magic != "oo1-sparse 1" || word != "sectors" || sectors == 0)
            return {};
        std::vector<uint8_t> bytes(static_cast<size_t>(sectors) * SECTOR);
        uint64_t lba = 0;
        std::string hex;
        while (in >> lba >> hex)
        {
            if (lba >= sectors || hex.size() != 2 * SECTOR)
                return {};
            for (size_t i = 0; i < SECTOR; ++i)
                bytes[static_cast<size_t>(lba) * SECTOR + i] =
                    static_cast<uint8_t>(std::stoul(hex.substr(2 * i, 2), nullptr, 16));
        }
        return bytes;
    }
    /// A file's bytes off a FAT card, by the emulator's reader; empty if it isn't there.
    std::vector<uint8_t> fat_file(const std::vector<uint8_t> &card, const std::string &path)
    {
        MemoryMedia media(card, "card");
        std::string error;
        auto v = FatVolume::open(media, error);
        FatVolume::Entry e;
        std::vector<FatVolume::Extent> ext;
        if (!v || v->find(path, e) != FatVolume::Status::Ok || v->extents(e, ext) != FatVolume::Status::Ok)
            return {};
        std::vector<uint8_t> out;
        for (const auto &x : ext)
            out.insert(out.end(), card.begin() + static_cast<std::ptrdiff_t>(x.card * SECTOR),
                       card.begin() + static_cast<std::ptrdiff_t>((x.card + x.count) * SECTOR));
        out.resize(e.size);
        return out;
    }
    /// An oodos-8m image's user-0 file (8 + 3, attributes ignored): every record of its entries, in extent order
    /// (EXM 1, 4 KB blocks, 16-bit pointers); and its user-0 names.
    std::vector<uint8_t> cpm_file(const std::vector<uint8_t> &img, const std::string &name)
    {
        std::vector<std::pair<unsigned, unsigned>> found;
        for (unsigned i = 0; i < 1024; ++i)
        {
            bool same = img[i * 32] == 0;
            for (unsigned c = 0; c < 11 && same; ++c)
                same = (img[i * 32 + 1 + c] & 0x7F) == static_cast<uint8_t>(name[c]);
            if (same)
                found.push_back({unsigned{img[i * 32 + 14]} * 32 + img[i * 32 + 12], i});
        }
        std::sort(found.begin(), found.end());
        std::vector<uint8_t> out;
        for (const auto &[ext, i] : found)
        {
            const uint8_t *e = &img[i * 32];
            const unsigned records = (ext & 1) * 128 + e[15];
            for (unsigned r = 0; r < records; ++r)
            {
                const unsigned k = static_cast<unsigned>(r * RECORD / 4096), block = e[16 + 2 * k] | e[17 + 2 * k] << 8;
                const size_t from = size_t{block} * 4096 + r * RECORD % 4096;
                out.insert(out.end(), img.begin() + static_cast<std::ptrdiff_t>(from),
                           img.begin() + static_cast<std::ptrdiff_t>(from + RECORD));
            }
        }
        return out;
    }
    std::set<std::string> cpm_names(const std::vector<uint8_t> &img)
    {
        std::set<std::string> out;
        for (unsigned i = 0; i < 1024; ++i)
            if (img[i * 32] == 0)
            {
                std::string n;
                for (unsigned c = 0; c < 11; ++c)
                    n += static_cast<char>(img[i * 32 + 1 + c] & 0x7F);
                out.insert(n);
            }
        return out;
    }
} // namespace

// 7g's review C-R1: the card make_card.sh --gwbasic makes is the one this suite builds. With GWBASIC_DEMO_CARD
// naming its demo.sparse (`make_card.sh --gwbasic --out DIR`), its A: holds, in user 0, each of card_files() byte for
// byte (GWBASIC.COM and .OVL as the build tree's, then whatever pads their last records; the text files whole), and
// besides them only the committed demo card's names; its README.TXT has GW-BASIC's lines. Unset, there is no card to
// read (ctest's runs: the card is made by hand, with Docker), and the case says so and passes. Guards the shipped
// card's script drifting from this suite's model of it. Seen failing with TUNE.BAS's file dropped from the script's
// list (the env set).
TEST(make_card_s_gwbasic_card_holds_what_this_suite_puts_on_it)
{
    const char *path = std::getenv("GWBASIC_DEMO_CARD");
    if (!path || !*path)
    {
        std::printf("  GWBASIC_DEMO_CARD not set: no make_card.sh --gwbasic card to compare\n");
        return;
    }
    const std::vector<uint8_t> card = sparse_at(path);
    REQUIRE(!card.empty());
    const std::vector<uint8_t> a = fat_file(card, "/OODOS/A.IMG"), committed = fat_file(sd_image("demo.sparse"), "/OODOS/A.IMG");
    REQUIRE(a.size() == (8u << 20) && committed.size() == (8u << 20));
    std::set<std::string> want = cpm_names(committed);
    for (const auto &[name, data] : card_files())
    {
        want.insert(name);
        const std::vector<uint8_t> on = cpm_file(a, name);
        const size_t size = (data.size() + RECORD - 1) / RECORD * RECORD;
        const bool same = on.size() == size && std::equal(data.begin(), data.end(), on.begin());
        std::printf("  %s: %zu bytes here, %zu on the card%s\n", name.c_str(), data.size(), on.size(), same ? "" : ": NOT THE SAME");
        CHECK(same);
    }
    const std::set<std::string> got = cpm_names(a);
    for (const std::string &n : got)
        if (!want.count(n))
            std::printf("  on the card's A: and not wanted: %s\n", n.c_str());
    for (const std::string &n : want)
        if (!got.count(n))
            std::printf("  wanted on the card's A: and not there: %s\n", n.c_str());
    CHECK(got == want);
    const std::vector<uint8_t> readme = cpm_file(a, "README  TXT");
    const std::string text(readme.begin(), readme.end());
    CHECK(text.find("GW-BASIC: at A>, type GWBASIC") != std::string::npos);
    CHECK(text.find("GW-BASIC's source is Microsoft's, under the MIT notice in LICENSE.TXT;") != std::string::npos);
    CHECK(text.find("START, on the front panel") != std::string::npos);
}

// The card as make_card.sh --gwbasic makes it: at A>, DIR lists GWBASIC.COM, GWBASIC.OVL, LICENSE.TXT and each of
// basic/'s programs (13: the eleven, TUNE and SUNSET13; FRACTALGFX as FRACTALG); TYPE LICENSE.TXT shows the MIT
// licence (unpaged: [NOPAGE]); GWBASIC runs from A: (its .OVL found there), FILES "*.BAS" lists the programs, and SYSTEM comes back to
// A>. Guards a 1.0 card whose GW-BASIC can't find its overlay, or a program left off. Seen failing with LICENSE.TXT
// left off the card's list (card_files).
TEST(the_card_carries_gw_basic_its_licence_and_the_programs)
{
    DemoRig r;
    REQUIRE(r.ok);
    const std::map<std::string, std::string> progs = programs();
    CHECK_EQ(progs.size(), 13u);
    CHECK(progs.count("TUNE") == 1 && progs.count("SUNSET13") == 1 && progs.count("FRACTALG") == 1);
    const std::string dir = r.to("DIR", "\r\nA>");
    for (const char *n : {"GWBASIC  COM", "GWBASIC  OVL", "LICENSE  TXT"})
        CHECK(dir.find(n) != std::string::npos);
    for (const auto &[n, path] : progs)
    {
        std::string shown = n;
        shown.resize(9, ' ');
        CHECK(dir.find(shown + "BAS") != std::string::npos);
    }
    const std::string lic = r.to("TYPE LICENSE.TXT [NOPAGE]", "\r\nA>");
    CHECK(lic.find("MIT License") != std::string::npos);
    CHECK(lic.find("Microsoft") != std::string::npos);
    REQUIRE(start_console(r));
    const std::string files = r.to("FILES \"*.BAS\"", "Ok\r\n");
    for (const auto &[n, path] : progs)
        CHECK(files.find(n) != std::string::npos);
    CHECK(!r.to("SYSTEM", "\r\nA>").empty());
}

// The text programs (console mode), each RUN from A: with its typed lines, against PC-BASIC's output for the same
// program and lines: ADDBIG (two 30-digit numbers), CPI, FIB (40 terms), FRACTAL, INTEREST (6%, 1,000, a year,
// monthly; interest.differ: the source's integer power, not PC-BASIC's), MONTEPI (300 darts: RND's own sequence, as
// PC-BASIC's), PI (20 digits), SUPERFIB (60 terms). Guards a program on the card that doesn't run as the manual's
// BASIC runs it. Seen failing with interest.differ left out (PC-BASIC's three cents).
TEST(the_text_programs_print_what_pc_basic_prints)
{
    DemoRig r;
    REQUIRE(r.ok);
    REQUIRE(start_console(r));
    const std::map<std::string, uint16_t> lab = lbl_map();
    REQUIRE(lab.count("INLIN0") == 1);
    for (const char *name : {"addbig", "cpi", "fib", "fractal", "interest", "montepi", "pi", "superfib"})
    {
        const bool typed = std::filesystem::exists(EXPECT + "/" + name + ".in");
        std::string got;
        if (typed)
            got = run_typed(r, name, lab.at("INLIN0"));
        else
        {
            std::string upper = name;
            for (char &c : upper)
                c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
            const std::string run = "RUN \"" + upper + "\"";
            const std::string o = r.to(run, "\r\nOk\r\n", ms(120000));
            got = o.size() >= run.size() + 2 + 4 ? o.substr(run.size() + 2, o.size() - run.size() - 2 - 4) : "<" + o + ">";
        }
        const std::string want = oracle(name);
        if (got != want)
            std::printf("  %s:\n    got  '%s'\n    want '%s'\n", name, vis(got).c_str(), vis(want).c_str());
        CHECK_EQ(got, want);
    }
}

// LIFE (basic/life.bas) on GW-BASIC's own screen: pattern 2, two gliders, typed at its INPUT; after a few
// generations the status line says "Gen n  Pop 10" (two gliders of five cells, far apart: the count stays 10) and
// the board shows 20 solid blocks (two a cell); a key stops it, "Stopped at generation". Guards LIFE's board drawn
// wrong on the card. Seen failing with the pattern typed as 3 (Pop 5 at the start, then more).
TEST(life_runs_its_two_gliders)
{
    DemoRig r;
    REQUIRE(r.ok);
    REQUIRE(start_screen(r));
    keys(r, "RUN \"LIFE\"\r");
    REQUIRE(until_row(r, "Pattern", ms(8000)) >= 0);
    keys(r, "2\r");
    REQUIRE(until_row(r, "Gen 3 ", ms(60000)) >= 0);
    const std::string status = line(r, 0);
    CHECK(status.find("Pop 10") != std::string::npos);
    unsigned blocks = 0;
    for (unsigned row = 1; row < 24; ++row)
        for (const char c : line(r, row))
            blocks += static_cast<unsigned char>(c) == 219;
    std::printf("  %s; %u blocks\n", status.c_str(), blocks);
    CHECK_EQ(blocks, 20u);
    press(r, 0x2C); // space
    CHECK(until_row(r, "Stopped at generation", ms(20000)) >= 0);
}

// TUNE (basic/tune.bas, written for the card: four phrases of our own in MF), on GW-BASIC's own screen (its CLS):
// its phrases printed as it goes, and
// the notes the card gets (SN_MUSIC's blocks, watched at the BDOS's entry): 27 notes, each's Hz the note table's in
// its octave (PLAY's O4 and > and <: the source's NOTTAB shifted, rounded by the last bit out) and its length T132's
// (L8 90 units of 2.5 ms, the last of each phrase L4 181, the tune's last L2 363). Guards the card's tune playing
// other notes than its text. Seen failing with phrase 4's "<" left out (its G an octave high).
TEST(tune_plays_its_four_phrases)
{
    DemoRig r;
    REQUIRE(r.ok);
    REQUIRE(start_screen(r));
    struct Note
    {
        unsigned hz, len;
    };
    std::vector<Note> notes;
    r.watch = [&](uint16_t pc) {
        const auto &g = r.cpu->regs();
        if (pc != 0x0203 || g.y != O_SOUND || g.x == 0)
            return;
        Bus &bus = r.machine->bus();
        const uint16_t at = static_cast<uint16_t>(g.a | g.x << 8);
        if (bus.peek(at) != SN_MUSIC)
            return;
        auto le = [](const std::vector<uint8_t> &b, size_t p, unsigned n) {
            uint32_t v = 0;
            for (unsigned i = 0; i < n; ++i)
                v |= static_cast<uint32_t>(b.at(p + i)) << (8 * i);
            return v;
        };
        std::vector<uint8_t> blk;
        for (uint16_t i = 0; i < 12; ++i)
            blk.push_back(bus.peek(static_cast<uint16_t>(at + i)));
        const uint32_t phys = le(blk, 3, 3), len = le(blk, 8, 3);
        std::vector<uint8_t> b;
        for (uint32_t i = 0; i < len && i < 4096; ++i)
            b.push_back(r.phys(phys + i));
        if (b.size() < 8)
            return;
        unsigned voices = 0;
        for (unsigned v = 0; v < 8; ++v)
            voices += b[1] >> v & 1;
        const uint32_t count = le(b, 4, 4);
        size_t p = 8 + 8 * voices;
        for (uint32_t k = 0; k < count && p < b.size(); ++k)
        {
            const unsigned kind = b[p] >> 4;
            if (kind == 1)
                notes.push_back({le(b, p + 1, 3) / 16, le(b, p + 4, 4)});
            p += kind == 0 ? 10 : kind == 1 ? 12 : kind == 2 ? 5 : kind == 3 ? 9 : 2;
        }
    };
    keys(r, "RUN \"TUNE\"\r");
    const int end = until_row(r, "The end.", ms(30000));
    r.watch = nullptr;
    REQUIRE(end >= 5);
    CHECK_EQ(line(r, 0).substr(0, 18), std::string("TUNE: four phrases"));
    CHECK_EQ(line(r, 1), std::string("Phrase 1 : C E G > C < B G E4"));
    CHECK_EQ(line(r, 4), std::string("Phrase 4 : C G E C < G > C2"));
    // The notes: C D E F G A B as 0 2 4 5 7 9 11, each with its octave.
    const unsigned NOTTAB[12] = {4186, 4435, 4699, 4978, 5274, 5588, 5920, 6272, 6645, 7040, 7459, 7902};
    auto hz = [&](unsigned i, unsigned oct) { return (NOTTAB[i] >> (7 - oct)) + ((NOTTAB[i] >> (6 - oct)) & 1); };
    const std::vector<std::pair<unsigned, unsigned>> want = {
        {0, 4}, {4, 4}, {7, 4}, {0, 5}, {11, 4}, {7, 4}, {4, 4},  // C E G > C < B G E4
        {2, 4}, {5, 4}, {9, 4}, {2, 5}, {0, 4}, {9, 4}, {5, 4},   // D F A > D < C A F4
        {4, 4}, {7, 4}, {11, 4}, {4, 5}, {2, 4}, {11, 4}, {7, 4}, // E G B > E < D B G4
        {0, 4}, {7, 4}, {4, 4}, {0, 4}, {7, 3}, {0, 4}};          // C G E C < G > C2
    REQUIRE(notes.size() == want.size());
    for (size_t i = 0; i < want.size(); ++i)
    {
        CHECK_EQ(notes[i].hz, hz(want[i].first, want[i].second));
        const unsigned units = i == want.size() - 1 ? 96000 / (132 * 2) : i % 7 == 6 ? 96000 / (132 * 4) : 96000 / (132 * 8);
        CHECK_EQ(notes[i].len, units * 2500u);
    }
}

// SUNSET13 (basic/sunset13.bas, written for the card: SCREEN 13, 640 x 480 at a byte a pixel in SCREEN 10's
// palette): its pixels against the program's own arithmetic. The left and right columns (x 0-199 and 441-639: clear
// of the sun and its path) are the sky's twelve bands of 25 rows, colour 16 + 40R + 5G + B for band K (R = K\2, G =
// K MOD 2 + K\4, B = 4 - K\3), down to row 299, then the sea's nine bands of 20 rows (16 + 5 x (2 - K\4) + 4 - K\3);
// the sun's centre above the horizon (320,250) and its path's strips on the sea (320, 307 + 20K) colour 252; its
// title on the text layer. A key ends it in SCREEN 0. Guards the card's picture drawn wrong. Seen failing with the
// sky's BF left off (each band an outline).
TEST(sunset13_draws_its_picture)
{
    DemoRig r;
    REQUIRE(r.ok);
    REQUIRE(start_screen(r));
    keys(r, "RUN \"SUNSET13\"\r");
    REQUIRE(until_row(r, "Press a key", ms(120000)) >= 0);
    CHECK(until_row(r, "Sunset, SCREEN 13", ms(100)) >= 0);
    unsigned bad = 0;
    for (unsigned y = 0; y < 480; ++y)
    {
        int want;
        if (y < 300)
        {
            const int k = static_cast<int>(y / 25);
            want = 16 + 40 * (k / 2) + 5 * (k % 2 + k / 4) + 4 - k / 3;
        }
        else
        {
            const int k = static_cast<int>((y - 300) / 20);
            want = 16 + 5 * (2 - k / 4) + 4 - k / 3;
        }
        for (unsigned x = 0; x < 640; x += 3)
        {
            if (x >= 200 && x <= 440)
                continue;
            const int got = pixel13(r, x, y);
            if (got != want && ++bad <= 4)
                std::printf("  (%u,%u): %d, want %d\n", x, y, got, want);
        }
    }
    CHECK_EQ(bad, 0u);
    CHECK_EQ(pixel13(r, 320, 250), 252);
    CHECK_EQ(pixel13(r, 270, 280), 252);
    for (unsigned k = 0; k < 9; ++k)
        CHECK_EQ(pixel13(r, 320, 307 + 20 * k), 252);
    press(r, 0x2C);
    CHECK(until_row(r, "Ok", ms(20000)) >= 0);
    CHECK_EQ(reg(r, L0 + L_CONFIG) & 7, 0);
}

int main()
{
    return run_all();
}
