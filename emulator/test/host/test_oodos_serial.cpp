/**
 * @file test_oodos_serial.cpp
 * @brief OODOS's serial receive buffer (hw/oodos.md, "OODOS: a receive buffer for the serial line"): the ring
 * the dispatcher fills from the serial card's COM1 (the TL16C552A, OODOS 0.23) and the BIOS empties, its
 * overflow rule, the warm boot's flush, its costs.
 * @copyright Copyright (c) 2024-2026 Jefferson J. Hunt (MIT)
 *
 * SERTEST (oodos/sys/test/sertest.s) is busy for a while with interrupts on and no BDOS call, so what comes on
 * the line meanwhile has only the ring to keep it, then reads AUX: by functions 7 and 3 and prints the count
 * and two Fletcher sums (the bytes' sum, and the sum of that after each: order counts). The line is either
 * paced (UartChannel::send_paced: one byte a character time whatever the chip holds, so a byte that finds the
 * 16-byte FIFO full is lost to an overrun, as on a real line) or the waiting sender (receive(), retried until
 * taken). With the ring full, OODOS leaves the bytes in the FIFO with its data interrupt off: 255 in the ring
 * and 16 in the FIFO are kept, where the 6551 kept 255 and 1.
 *
 * A SERTEST unit of busy is 329,728 cycles (about 46 ms) and a little; a byte at 19,200 baud 3,729 cycles.
 */

#include "harness.h"
#include "oodos_rig.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <map>
#include <memory>
#include <string>
#include <vector>

#include <unistd.h>

using namespace ooe::test;
using namespace ooe::emu;
using namespace oodos_rig;
using namespace oodos_rig::ccp;

namespace
{
    /// 19,200 baud, 8-N-1: 160 x 6 crystal clocks of 1.8432 MHz, to the nearest cycle (3,729 at 7.16 MHz)
    constexpr uint32_t BYTE_CYCLES = static_cast<uint32_t>((160ull * 6 * clock::NATIVE_HZ + 921'600) / 1'843'200);
    constexpr uint32_t AREA = 0x2000;      ///< SERTEST's event area, in block 0
    constexpr unsigned EV_VBGO = 12, EV_RXCNT = 13, EV_RXCNT2 = 14; ///< oodos.inc's

    /// n bytes of a pattern with every value in it.
    std::string pattern(size_t n, unsigned seed = 0)
    {
        std::string s;
        for (size_t i = 0; i < n; ++i)
            s += static_cast<char>((i * 7 + 3 + seed) & 0xFF);
        return s;
    }
    /// SERTEST's "N nnnn A aaaa B bbbb" for these bytes.
    std::string sums(const std::string &bytes, const std::string &suffix = "")
    {
        unsigned a = 0, b = 0;
        for (const char c : bytes)
        {
            a = (a + static_cast<uint8_t>(c)) & 0xFFFF;
            b = (b + a) & 0xFFFF;
        }
        char t[64];
        std::snprintf(t, sizeof t, "%04X A%s %04X B%s %04X", static_cast<unsigned>(bytes.size()), suffix.c_str(), a,
                      suffix.c_str(), b);
        return t;
    }
    std::string ran(CcpRig &r, size_t from)
    {
        if (!r.until("\r\nA>", ms(8000), from))
            r.tail();
        return r.out.substr(from);
    }
    uint8_t rxhead(Rig &r) { return r.phys(SYS_BLOCK_PHYS + sym("RXHEAD")); }

    /// Each dispatcher pass over a stretch, from the interrupt's first cycle (7 before IRQ) to its RTI's last
    /// (IRQEND's, 6): those that took a byte into the ring and nothing else (no tick, no frame), and the
    /// longest of all.
    struct Passes
    {
        std::map<unsigned, unsigned> bytes; ///< cycles, and how many passes took them
        std::vector<std::pair<unsigned, unsigned>> takes; ///< each pass that took bytes alone: the bytes, its cycles
        unsigned longest{0};
        /// The cycles a byte over the passes that took bytes alone.
        double per_byte() const
        {
            uint64_t b = 0, c = 0;
            for (const auto &[k, n] : takes)
                b += k, c += n;
            return b ? static_cast<double>(c) / static_cast<double>(b) : 0;
        }
        unsigned max_byte() const { return bytes.empty() ? 0 : bytes.rbegin()->first; }
        unsigned n() const
        {
            unsigned k = 0;
            for (const auto &[c, m] : bytes)
                k += m;
            return k;
        }
        void print(const char *what) const
        {
            std::printf("  %s: longest pass %u;", what, longest);
            for (const auto &[c, m] : bytes)
                std::printf(" %u x%u", c, m);
            std::printf("\n");
        }
    };
    Passes time_passes(Rig &r, const std::function<bool()> &done, uint64_t budget)
    {
        Passes out;
        const uint16_t irq = sym("IRQ"), end = sym("IRQEND"), tick = sym("TICK");
        bool ticked = false;
        const uint32_t frames = SYS_BLOCK_PHYS + sym("FRAMES");
        uint64_t c0 = 0;
        uint8_t head = 0, f = 0;
        uint32_t m = 0;
        bool in = false;
        r.watch = [&](uint16_t pc) {
            if (pc == tick)
                ticked = true;
            if (pc == irq)
            {
                c0 = r.cpu->cycles() - 7;
                head = rxhead(r);
                f = r.phys(frames);
                m = ms_count(r);
                ticked = false;
                in = true;
            }
            else if (pc == end && in)
            {
                const unsigned c = static_cast<unsigned>(r.cpu->cycles() + 6 - c0);
                out.longest = std::max(out.longest, c);
                const unsigned k = static_cast<uint8_t>(rxhead(r) - head);
                if (k == 1 && r.phys(frames) == f && ms_count(r) == m && !ticked)
                    ++out.bytes[c];
                if (k >= 1 && r.phys(frames) == f && ms_count(r) == m && !ticked)
                    out.takes.push_back({k, c});
                in = false;
            }
        };
        const uint64_t stop = r.cpu->cycles() + budget;
        while (!done() && r.cpu->cycles() < stop)
            r.run(10'000);
        r.watch = nullptr;
        return out;
    }

    /// A stand-in IIe ROM (16 KB): the IIe's ID byte and a loop at reset, in a file of the test's own, removed
    /// when it goes.
    struct IieRom
    {
        std::string path = (std::filesystem::temp_directory_path() /
                            ("test_oodos_serial_" + std::to_string(::getpid()) + "_iie.rom")).string();
        IieRom()
        {
            std::vector<char> rom(0x4000, static_cast<char>(0xEA));
            rom[0x3BB3] = 0x06; // $FBB3: a IIe
            rom[0x3A00] = static_cast<char>(0x4C); // $FA00: JMP $FA00
            rom[0x3A01] = 0x00;
            rom[0x3A02] = static_cast<char>(0xFA);
            rom[0x3FFC] = 0x00; // RESET
            rom[0x3FFD] = static_cast<char>(0xFA);
            std::ofstream(path, std::ios::binary).write(rom.data(), static_cast<std::streamsize>(rom.size()));
        }
        IieRom(const IieRom &) = delete;
        IieRom &operator=(const IieRom &) = delete;
        ~IieRom() { std::remove(path.c_str()); }
    };
} // namespace

TEST(a_paced_burst_while_a_program_is_busy_arrives_whole_and_in_order)
{
    // T1: 200 bytes at 19,200 (104 ms) while SERTEST is busy for 6 units (about 280 ms): every one in the
    // ring, in order, none overrun in the chip. Before the ring, the 6551's one byte was all there was.
    CcpRig r;
    REQUIRE(r.ok);
    const std::string data = pattern(200);
    const size_t from = start(r, "sertest.com", " R06");
    r.com().send_paced(data);
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "N"), sums(data));
    CHECK_EQ(field(o, "S7"), std::string("00"));
    CHECK_EQ(r.com().overruns(), 0u);
}

TEST(a_paste_longer_than_the_ring_by_the_waiting_sender_arrives_whole_through_rts)
{
    // T2: 600 bytes by the waiting sender (each offered until the chip takes it, as the console and the
    // WebUI's Terminal send, which wait while RTS is low or the FIFO is full) into a program busy for about
    // 0.9 s: the ring's room falls to RX_LOW, RTS drops and the sender waits, so the ring never fills (no
    // RX_STOPPED); reading raises RTS again at RX_HIGH, and all 600 come in order, none dropped. Must fail with
    // RX_LOW 0 (RTS held only when the ring is full: the ring stops).
    CcpRig r;
    REQUIRE(r.ok);
    const std::string data = pattern(600, 1);
    const uint32_t flg = SYS_BLOCK_PHYS + sym("RXFLG");
    bool held = false, stopped = false;
    const size_t from = start(r, "sertest.com", " R14");
    for (const char c : data)
        for (int i = 0; i < 100'000 && !r.com().receive(static_cast<uint8_t>(c)); ++i)
        {
            held = held || !r.com().rts();
            stopped = stopped || (r.phys(flg) & 0x80);
            r.run(200);
        }
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "N"), sums(data));
    CHECK_EQ(field(o, "S7"), std::string("00"));
    CHECK(held);
    CHECK(!stopped);
    CHECK(r.com().rts()); // raised again once read
}

TEST(a_paced_stream_past_a_full_ring_keeps_its_first_271_and_the_chip_overruns_the_rest)
{
    // T3: 400 bytes at 19,200 (208 ms) into a program busy for 10 units (about 460 ms): 255 in the ring, the
    // next 16 left in the FIFO with its data interrupt off, and the other 129 lost to the chip's overrun, as
    // on a real line with no flow control. Nothing in the ring is written over.
    CcpRig r;
    REQUIRE(r.ok);
    const std::string data = pattern(400, 2);
    const size_t from = start(r, "sertest.com", " R0A");
    r.com().send_paced(data);
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "N"), sums(data.substr(0, 271)));
    CHECK_EQ(r.com().overruns(), 129u);
}

TEST(a_burst_s_tail_below_the_trigger_comes_by_the_timeout_with_no_bdos_call)
{
    // U4: 203 bytes at 19,200 into a program busy (no BDOS call) with a layout-2 area open: the FIFO's trigger of 8
    // takes 200 of them, and the last 3, below it, come by the character timeout (4 character times later), as
    // data, not a stray: all 203 in the ring while the program is still busy, and no DEAFEN (the USB card's events
    // for the area stay on). Must fail with SERID6 serving IIR's data ($04) alone.
    CcpRig r;
    REQUIRE(r.ok);
    const std::string data = pattern(203, 14);
    const size_t from = start(r, "sertest.com", " R062");
    const uint32_t evon = SYS_BLOCK_PHYS + sym("EVON");
    for (int i = 0; i < 100 && !r.phys(evon); ++i)
        r.run(1000);
    const uint8_t head0 = rxhead(r);
    r.com().send_paced(data);
    for (int i = 0; i < 1000 && r.com().paced_waiting(); ++i)
        r.run(1000);
    r.run(6 * BYTE_CYCLES); // the timeout's 4 character times, and some
    CHECK_EQ(static_cast<uint8_t>(rxhead(r) - head0), 203);
    CHECK_EQ(r.com().rx_count(), 0u);
    CHECK_EQ(r.machine->bus().peek(0xC5B0), 0x0F); // USB_IEN: no DEAFEN
    CHECK(r.out.find("\r\nN ", from) == std::string::npos); // still busy
    CHECK_EQ(field(ran(r, from), "N"), sums(data));
}

TEST(output_waits_while_the_far_end_holds_cts_low)
{
    // U4: RTS/CTS on COM1 (the owner's answer 2): with CTS low TTYPUT sends nothing; the prompt a program's end
    // prints comes once CTS rises. Must fail with TTYPUT not looking at CTS.
    CcpRig r;
    REQUIRE(r.ok);
    const size_t from = start(r, "sertest.com", " Z04"); // busy about 185 ms, then the warm boot's prompt
    r.run(ms(20));
    r.com().set_cts(false);
    const size_t held = r.out.size();
    r.run(ms(600));
    CHECK_EQ(r.out.size(), held);
    r.com().set_cts(true);
    CHECK(r.until("\r\nA>", ms(500), from));
}

TEST(a_paced_stream_costs_the_tick_nothing)
{
    // T5: through a second of a stream (250 bytes, one each 28,636 cycles) there is no tick's pass at all (north
    // bridge revision 4: with no hook and no area the bridge doesn't interrupt; it was 143 cycles a ms with no area). The ms counted is printed as a record only: it is the bridge's, which
    // counts the cycles whatever OODOS does, so a check of it couldn't fail (review r1's T8).
    CcpRig r;
    REQUIRE(r.ok);
    const uint16_t irq = sym("IRQ"), end = sym("IRQEND");
    std::map<unsigned, unsigned> ticks;
    uint64_t c0 = 0;
    uint8_t head = 0, l = 0, h = 0;
    bool in = false;
    r.watch = [&](uint16_t pc) {
        if (pc == irq)
            c0 = r.cpu->cycles() - 7, l = r.nb(8), h = r.nb(9), head = rxhead(r), in = true;
        else if (pc == end && in)
        {
            if (l == 0xFF && h == 0xDF && rxhead(r) == head) // the bridge's tick alone (N9), no byte with it
                ++ticks[static_cast<unsigned>(r.cpu->cycles() + 6 - c0)];
            in = false;
        }
    };
    const size_t from = start(r, "sertest.com", " R16");
    const uint64_t cyc0 = r.cpu->cycles();
    const uint32_t ms0 = ms_count(r);
    r.com().send_paced(pattern(250, 4), clock::NATIVE_HZ * 4 / 1000); // a byte every 4 ms
    r.run(ms(1000));
    const double want = static_cast<double>(r.cpu->cycles() - cyc0) / (clock::NATIVE_HZ / 1000.0);
    const uint32_t got = ms_count(r) - ms0;
    r.watch = nullptr;
    unsigned best = 0, n = 0;
    for (const auto &[c, k] : ticks)
        if (k > n)
            best = c, n = k;
    std::printf("  a tick: %u cycles (x%u); %u ms counted in %.1f\n", best, n, got, want);
    CHECK(ticks.empty()); // no tick alone (143 cycles at revision 3, 142 at N10; 162 with timer 1's)
    ran(r, from);
    CHECK_EQ(r.com().overruns(), 0u);
}

TEST(a_stream_costs_the_dispatcher_111_cycles_a_byte_or_141_with_an_area_and_no_pass_reaches_a_character_time)
{
    // T6 (OODOS 0.23, the FIFO at the trigger of 8): the dispatcher's passes that took bytes and nothing else (no
    // tick, no frame), the interrupt's 7 and the RTI included, over a paced stream of 200 bytes, with no event area
    // and with a layout 1 area (EV_RXCNT written through W1): their cycles over the bytes they took, at most the
    // record's figure + 4 (a record: the figures it was set from are printed). And no pass of any kind through the
    // stream is as long as a character time (3,729 at 19,200).
    const double ceiling[2] = {111.2, 141.2}; // set 2026-11-28 (U4) at 107.2 and 137.2, + 4
    int i = 0;
    for (const char *tail : {" R06", " R061"})
    {
        CcpRig r;
        REQUIRE(r.ok);
        const size_t from = start(r, "sertest.com", tail);
        r.com().send_paced(pattern(200, 5));
        const Passes p = time_passes(r, [&] { return r.com().paced_waiting() == 0; }, ms(400));
        unsigned bytes = 0;
        for (const auto &[k, c] : p.takes)
            bytes += k;
        std::printf("  %s: %.1f cycles a byte over %zu passes taking %u bytes; longest pass %u\n", tail, p.per_byte(),
                    p.takes.size(), bytes, p.longest);
        CHECK(bytes >= 150);
        CHECK(p.per_byte() <= ceiling[i++]);
        CHECK(p.longest < BYTE_CYCLES);
        ran(r, from);
        CHECK_EQ(r.com().overruns(), 0u);
    }
}

TEST(a_lone_key_costs_the_dispatcher_320_cycles_at_most)
{
    // T6b: a byte alone, below the trigger, comes by the timeout 4 character times later: that pass, with no event
    // area and with a layout 1 area, at most 320 cycles (the plan's gate since the ring) and the record's figure + 4.
    const unsigned ceiling[2] = {288u, 318u}; // set 2026-11-28 (U4) at 284 and 314, + 4
    int i = 0;
    for (const char *tail : {" R04", " R041"})
    {
        CcpRig r;
        REQUIRE(r.ok);
        const size_t from = start(r, "sertest.com", tail);
        r.run(ms(20));
        Passes p;
        for (int k = 0; k < 5; ++k) // five lone keys, 20 ms apart
        {
            r.com().send_paced("k");
            const Passes q = time_passes(r, [] { return false; }, ms(20));
            for (const auto &[c, n] : q.bytes)
                p.bytes[c] += n;
        }
        p.print(tail);
        CHECK(p.n() >= 4);
        CHECK(p.max_byte() <= 320);
        CHECK(p.max_byte() <= ceiling[i++]);
        ran(r, from);
    }
}

TEST(apple_ii_mode_leaves_both_uarts_interrupts_off)
{
    // T7: leaving OODOS for Apple II mode (APPLE2: function 75, A = 1) turns both UARTs' interrupts off
    // (CLKOFF), or a byte on the line would pull /IRQ in Apple II mode. The /RESET on the way in reaches the
    // TL16C552A too (the owner's answer 3, 2026-11-28), which clears IER and MCR whatever CLKOFF did.
    const IieRom iie;
    CcpRig r({iie.path});
    REQUIRE(r.ok);
    CHECK_EQ(r.com().ier(), UartChannel::IER_DATA); // on under OODOS
    r.machine->bus().write(0xC309, UartChannel::IER_DATA); // COM2's too, as a program might leave it
    r.type("APPLE2\r");
    for (int i = 0; i < 40 && !r.bridge().apple(); ++i)
        r.run(ms(50));
    REQUIRE(r.bridge().apple());
    CHECK_EQ(r.com(0).ier(), 0);
    CHECK_EQ(r.com(1).ier(), 0);
    r.com().send_paced("x", 100); // a byte on the line, which the monitor's IER 0 leaves quiet (RTS is low: paced)
    r.run(1000);
    CHECK_EQ(r.com().rx_count(), 1u);
    CHECK(!r.machine->serial_card()->irq());
}

TEST(the_warm_boot_empties_the_ring)
{
    // T8: 50 bytes, a line with its CR, come while a program is busy and it ends without reading them: the
    // warm boot empties the ring, so the CCP doesn't take them as a command, and the next program finds
    // nothing waiting.
    CcpRig r;
    REQUIRE(r.ok);
    const std::string line = "SERIALDATAABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789XYZ\r";
    REQUIRE(line.size() == 50);
    const size_t from = start(r, "sertest.com", " Z06");
    r.com().send_paced(line);
    const std::string o = ran(r, from);
    r.run(ms(300)); // the CCP's prompt waiting: anything it took would be echoed by now
    const std::string after = r.out.substr(from);
    CHECK(after.find("SERIALDATA") == std::string::npos);
    if (after.find("SERIALDATA") != std::string::npos)
        r.tail();
    const size_t q = start(r, "sertest.com", " Q");
    CHECK_EQ(field(ran(r, q), "S7"), std::string("00"));
}

TEST(a_stopped_receiver_starts_again_when_the_program_reads)
{
    // T9: T3's overflow, the receiver stopped with 16 bytes in the FIFO; the program reads (271 come, the FIFO's
    // through SRPULL) and is busy again: 100 more bytes paced then all come, the line taking bytes again.
    CcpRig r;
    REQUIRE(r.ok);
    const std::string first = pattern(400, 6), second = pattern(100, 7);
    const size_t from = start(r, "sertest.com", " P0A");
    r.com().send_paced(first);
    REQUIRE(r.until("\r\nN ", ms(4000), from));
    r.com().send_paced(second);
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "N"), sums(first.substr(0, 271)));
    CHECK_EQ(field(o, "N2"), sums(second, "2"));
    CHECK_EQ(r.com().overruns(), 129u);
}

TEST(the_warm_boot_undoes_a_program_s_ier_and_mcr_and_keeps_oodos_s_data_interrupt)
{
    // T10: a program leaves COM1 as it likes, against the rules: the line in loopback, and IER with THR empty
    // and modem status on (THR empty interrupting at once). DEAFEN, from the stray source (SERID6 finds no
    // byte waiting) and at the warm boot, puts OODOS's back: IER the data interrupt alone, MCR DTR,
    // RTS and OUT2.
    using U = UartChannel;
    CcpRig r;
    REQUIRE(r.ok);
    CHECK_EQ(r.com().ier(), U::IER_DATA);
    CHECK_EQ(r.com().mcr(), U::MCR_DTR | U::MCR_RTS | U::MCR_OUT2);
    const size_t from = start(r, "sertest.com", " Z02"); // busy, then a program's end: the warm boot
    r.run(ms(10));
    r.machine->bus().write(0xC304, U::MCR_DTR | U::MCR_RTS | U::MCR_OUT2 | U::MCR_LOOP); // behind OODOS's back
    r.machine->bus().write(0xC301, U::IER_DATA | U::IER_THRE | U::IER_MODEM);
    ran(r, from);
    CHECK_EQ(r.com().ier(), U::IER_DATA);
    CHECK_EQ(r.com().mcr(), U::MCR_DTR | U::MCR_RTS | U::MCR_OUT2);
    const std::string d = r.cmd("dir m:"); // the line both ways again: echoed, answered, prompted
    CHECK(d.find("dir m:\r\n") == 0);
}

TEST(the_warm_boot_puts_back_the_line_a_program_changed)
{
    // U5: a program sets COM1 to 300 baud 7-E-1 (against the rules, as one might for its own line): the warm boot
    // puts back CHRTBL's TTY, 19,200 8-N-1 (the divisor 6, LCR $03). Must fail with the warm boot not doing so.
    using U = UartChannel;
    CcpRig r;
    REQUIRE(r.ok);
    const size_t from = start(r, "sertest.com", " Z02");
    r.run(ms(10));
    r.machine->bus().write(0xC303, U::LCR_DLAB); // behind OODOS's back
    r.machine->bus().write(0xC300, 384 & 0xFF);
    r.machine->bus().write(0xC301, 384 >> 8);
    r.machine->bus().write(0xC303, 0x1A);
    CHECK_EQ(r.com().divisor(), 384);
    ran(r, from);
    CHECK_EQ(r.com().divisor(), 6);
    CHECK_EQ(r.com().lcr(), 0x03);
}

// ---- U6: COM2 ---------------------------------------------------------------------------------------------

TEST(com2_s_bytes_go_to_its_own_ring_and_count_at_plus_14)
{
    // U6: 50 bytes on COM2 while a program is busy with a layout 1 area open: into COM2's ring at $0E00, in order,
    // counted at the area's +14 (EV_RXCNT2); COM1's ring and its +13 untouched. Must fail with COM2's service on
    // COM1's index.
    CcpRig r;
    REQUIRE(r.ok);
    const uint32_t evon = SYS_BLOCK_PHYS + sym("EVON");
    const size_t from = start(r, "sertest.com", " R061");
    for (int i = 0; i < 100 && !r.phys(evon); ++i)
        r.run(1000);
    const uint8_t h1 = rxhead(r), h2 = r.phys(SYS_BLOCK_PHYS + sym("RXHEAD2"));
    const std::string data = pattern(50, 15);
    r.com(1).send_paced(data);
    for (int i = 0; i < 1000 && r.com(1).paced_waiting(); ++i)
        r.run(1000);
    r.run(6 * BYTE_CYCLES);
    CHECK_EQ(static_cast<uint8_t>(r.phys(SYS_BLOCK_PHYS + sym("RXHEAD2")) - h2), 50);
    bool same = true;
    for (unsigned i = 0; i < 50; ++i)
        same = same && r.phys(SYS_BLOCK_PHYS + 0x0E00 + static_cast<uint8_t>(h2 + i)) == static_cast<uint8_t>(data[i]);
    CHECK(same);
    CHECK_EQ(r.phys(AREA + EV_RXCNT2), 50);
    CHECK_EQ(r.phys(AREA + EV_RXCNT), 0);
    CHECK_EQ(rxhead(r), h1);
    CHECK_EQ(r.com(1).overruns(), 0u);
    CHECK_EQ(field(ran(r, from), "N").substr(0, 4), std::string("0000")); // AUX: is TTY's: COM1, nothing there
}

TEST(device_aux_tty2_makes_function_3_read_com2)
{
    // U6: DEVICE AUX:=TTY2 (CHRTBL's fourth device), then SERTEST reads AUX: by functions 7 and 3: COM2's 30 bytes
    // come, in order, and none of COM1's 5. Must fail with TTY2's input wired to TTY's.
    CcpRig r;
    REQUIRE(r.ok);
    r.put_util("device");
    CHECK(r.cmd("m:device aux:=tty2").find("Invalid") == std::string::npos);
    const std::string two = pattern(30, 16), one = pattern(5, 17);
    const size_t from = start(r, "sertest.com", " R04");
    r.com(1).send_paced(two);
    r.com(0).send_paced(one);
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "N"), sums(two));
    if (field(o, "N") != sums(two))
        r.tail(600);
}

// ---- S3: the event area's EV_RXCNT and function 85 ------------------------------------------------------

TEST(the_event_area_s_plus_13_counts_each_byte_from_0_at_the_open)
{
    // R1: with a layout 1 area and with a layout 2 one, +13 (EV_RXCNT) counts the bytes the ring took, modulo
    // 256; +14 (COM2's) and +15 stay 0, and +12 (EV_VBGO, whose bits start vertical-blank copies) stays 0. A
    // second program's area at the same place starts again from 0.
    for (const char *layout : {"1", "2"})
    {
        CcpRig r;
        REQUIRE(r.ok);
        // Each stream once the area is open (EVON): what the ring takes before that isn't counted.
        const uint32_t evon = SYS_BLOCK_PHYS + sym("EVON");
        REQUIRE(r.phys(evon) == 0);
        size_t from = start(r, "sertest.com", std::string(" R06") + layout);
        for (int i = 0; i < 100 && !r.phys(evon); ++i)
            r.run(1000);
        r.com().send_paced(pattern(200, 8));
        CHECK_EQ(field(ran(r, from), "N").substr(0, 4), std::string("00C8"));
        CHECK_EQ(r.phys(AREA + EV_RXCNT), 200);
        CHECK_EQ(r.phys(AREA + EV_RXCNT2), 0);
        CHECK_EQ(r.phys(AREA + 15), 0);
        CHECK_EQ(r.phys(AREA + EV_VBGO), 0);
        from = start(r, "sertest.com", std::string(" R02") + layout);
        for (int i = 0; i < 100 && !r.phys(evon); ++i)
            r.run(1000);
        r.com().send_paced(pattern(10, 9));
        CHECK_EQ(field(ran(r, from), "N").substr(0, 4), std::string("000A"));
        CHECK_EQ(r.phys(AREA + EV_RXCNT), 10);
    }
}

TEST(with_no_event_area_nothing_is_written_where_one_was)
{
    // R2: an area opened and closed, its 256 bytes then $5A: a stream after it writes none of them.
    CcpRig r;
    REQUIRE(r.ok);
    const size_t from = start(r, "sertest.com", " R06X");
    r.com().send_paced(pattern(200, 10));
    CHECK_EQ(field(ran(r, from), "N").substr(0, 4), std::string("00C8"));
    bool kept = true;
    for (unsigned i = 0; i < 256; ++i)
        kept = kept && r.phys(AREA + i) == 0x5A;
    CHECK(kept);
}

TEST(function_85_says_the_ring_s_state_and_flushes_it)
{
    // R3-R5 (function 85 as OODOS 0.23 lays it out): T3's overflow (400 paced bytes into a full ring), then
    // SERTEST's S: SR_INFO, both ports; SR_STATUS stopped and RTS held, 255 waiting, no room, 1 overrun seen (the
    // chip's OE, seen by the first LSR read after it: TTYPUT's, as the INFO lines go out) and SF_OVERRUN among the
    // errors; one byte read, so SRPULL takes one of the FIFO's 16: 255 waiting again, stopped again (15 still in
    // the FIFO), the errors told so cleared; port 2 and operation 8 refused; SR_FLUSH: empty, the count 0, RTS
    // up; and the line takes bytes again.
    CcpRig r;
    REQUIRE(r.ok);
    const std::string data = pattern(400, 11), after = pattern(50, 12);
    const size_t from = start(r, "sertest.com", " S0A");
    r.com().send_paced(data);
    REQUIRE(r.until("\r\nSTB3 ", ms(6000), from));
    REQUIRE(r.until("\r\n", ms(500), r.out.rfind("STB3 ")));
    r.com().send_paced(after);
    const std::string o = ran(r, from);
    char got[8];
    std::snprintf(got, sizeof got, "%02X", static_cast<uint8_t>(data[0]));
    CHECK_EQ(field(o, "INFO"), std::string("03 FF"));
    CHECK_EQ(field(o, "INFOB"), std::string("03FF10")); // COM1 and COM2, the ring's 255, the FIFO's 16
    CHECK_EQ(field(o, "ST"), std::string("FF B3"));       // stopped, RTS held, CTS, DSR and DCD
    CHECK_EQ(field(o, "STB").substr(0, 12), std::string("FF000100B302")); // +7: the overrun (+8, the transmit room, varies)
    CHECK_EQ(field(o, "GOT"), std::string(got));
    CHECK_EQ(field(o, "ST2"), std::string("FF B3"));
    CHECK_EQ(field(o, "STB2").substr(0, 12), std::string("FF000100B300")); // the errors told, so cleared
    CHECK_EQ(field(o, "BAD2"), std::string("FF FF"));
    CHECK_EQ(field(o, "BAD8"), std::string("FF FF"));
    CHECK_EQ(field(o, "FL"), std::string("00 00"));
    CHECK_EQ(field(o, "ST3"), std::string("00 B0"));
    CHECK_EQ(field(o, "STB3").substr(0, 12), std::string("00FF0000B000"));
    CHECK_EQ(field(o, "N"), sums(after));
    CHECK_EQ(r.com().overruns(), 129u);
}

// ---- U7: function 85 as OODOS 0.23 lays it out -----------------------------------------------------------

TEST(sr_setline_reaches_the_divisor_and_lcr_and_sr_getline_reads_them_back)
{
    // U7: SR_SETLINE on COM2 (port 1): the divisor 12 (9,600), format $1A (7 bits, even parity), flow RTS/CTS: DLL,
    // DLM and LCR as given, GETLINE's +2-5 the same; the divisor 0 and a flow of 2 refused; the warm boot puts
    // TTY2's 19,200 8-N-1 back. Must fail with DLL and DLM swapped.
    CcpRig r;
    REQUIRE(r.ok);
    const size_t from = start(r, "sertest.com", " L01");
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "SL"), std::string("00 00"));
    CHECK_EQ(field(o, "GL"), std::string("0C001A01"));
    CHECK_EQ(field(o, "SL0"), std::string("FF FF"));
    CHECK_EQ(field(o, "SLF"), std::string("FF FF"));
    // SLB (OODOS 0.25, the interface audit, F3): LCR's bit 6 (break) in the format is refused, not masked off, so
    // it can be given a meaning later. Must fail with the format masked by UART_LCR_FMT again.
    CHECK_EQ(field(o, "SLB"), std::string("FF FF"));
    CHECK_EQ(r.com(1).divisor(), 6); // the warm boot's
    CHECK_EQ(r.com(1).lcr(), 0x03);
}

TEST(sr_setline_sets_the_chip_as_asked)
{
    // U7: the same, the chip looked at while the program is still running (before the warm boot).
    CcpRig r;
    REQUIRE(r.ok);
    const size_t from = start(r, "sertest.com", " L01");
    REQUIRE(r.until("\r\nGL ", ms(3000), from));
    CHECK_EQ(r.com(1).divisor(), 12);
    CHECK_EQ(r.com(1).lcr(), 0x1A);
    ran(r, from);
}

TEST(sr_status_s_register_form_leaves_the_errors_for_the_block_form)
{
    // Review round 1's F6: an overrun on COM1 (its interrupt off behind OODOS's back, 24 bytes sent at the line's
    // rate into the 16-byte FIFO), then SR_STATUS by the register form (X = 0), which returns no errors, then by a
    // block: its +7 still says SF_OVERRUN. Must fail with the register form clearing them (O1 00).
    CcpRig r;
    REQUIRE(r.ok);
    const size_t from = start(r, "sertest.com", " O04");
    r.run(ms(20));
    r.machine->bus().write(0xC301, 0x00); // COM1's IER 0
    r.com().send_paced(std::string(24, 'k'));
    r.run(ms(20));
    REQUIRE(r.com().overruns() > 0);
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "O1"), std::string("02")); // SF_OVERRUN
}

TEST(sr_status_pulls_the_fifo_first_and_its_errors_clear_once_told)
{
    // U7: five bytes held in COM2's FIFO with its interrupt off (behind OODOS's back), one with a parity error:
    // SR_STATUS takes them in first, so it says 5 waiting (EW), and its +7 says SF_PARITY the first time (E1) and
    // nothing the second (E2). Must fail with no pull (0 waiting, no error seen), and with the errors never
    // cleared (E2 $04).
    CcpRig r;
    REQUIRE(r.ok);
    const size_t from = start(r, "sertest.com", " E04");
    r.run(ms(20));
    r.machine->bus().write(0xC309, 0x00); // COM2's IER 0
    for (const uint8_t b : {'a', 'b', 'c'})
        REQUIRE(r.com(1).receive(b));
    REQUIRE(r.com(1).receive('d', UartChannel::LSR_PE));
    REQUIRE(r.com(1).receive('e'));
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "EW"), std::string("05"));
    CHECK_EQ(field(o, "E1"), std::string("04"));
    CHECK_EQ(field(o, "E2"), std::string("00"));
}

TEST(sr_write_and_sr_read_dont_wait_and_sr_modem_sets_dtr)
{
    // U7: SR_WRITE on COM2 takes 16 bytes at once (the FIFO's room, as OODOS counts it) and refuses the 17th with
    // 1 rather than wait; SR_READ with nothing waiting says X = $FF at once; SR_MODEM with SM_DTR alone (COM2's
    // flow off) leaves MCR DTR and OUT2, RTS dropped, and gives the lines (CTS, DSR, DCD: $B0). Must fail with
    // SR_WRITE waiting for room.
    CcpRig r;
    REQUIRE(r.ok);
    const size_t from = start(r, "sertest.com", " W01");
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "WN"), std::string("10"));
    CHECK_EQ(field(o, "WR"), std::string("01 00"));
    CHECK_EQ(field(o, "RN"), std::string("00"));
    CHECK_EQ(field(o, "MO"), std::string("B0 00"));
    // MOX (OODOS 0.25, F3): a bit past SM_DTR and SM_RTS refused. Must fail with the other bits ignored again.
    CHECK_EQ(field(o, "MOX"), std::string("FF FF"));
}

TEST(sr_info_says_no_ports_without_the_card)
{
    // U7: SR_INFO with VIAL 0, as CLKINIT leaves it with no serial card (put there while the program is busy, and
    // back after): no ports, the ring's size as ever. Must fail with SR_INFO not looking.
    CcpRig r;
    REQUIRE(r.ok);
    const uint32_t vial = SYS_BLOCK_PHYS + sym("VIAL");
    const uint8_t was = r.phys(vial);
    const size_t from = start(r, "sertest.com", " I04");
    r.run(ms(20));
    r.poke(vial, 0);
    REQUIRE(r.until("\r\nINFO ", ms(3000), from));
    r.poke(vial, was);
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "INFO"), std::string("00 FF"));
}

// ---- U8: LST: on the serial card's LPT ---------------------------------------------------------------------

namespace
{
    /// A text file's bytes to its ^Z: 3 lines, CR LF, then ^Z padding to a record.
    std::vector<uint8_t> text_file()
    {
        const std::string t = "PRINTED BY PIP\r\nON THE LPT\r\nTHE END\r\n";
        std::vector<uint8_t> v(t.begin(), t.end());
        while (v.size() % 128)
            v.push_back(0x1A);
        return v;
    }
}

TEST(pip_to_lst_lands_on_the_printer_waiting_out_busy)
{
    // U8: PIP LST:=M:X.TXT with a printer on the LPT that is BUSY 2,000 cycles a byte: every byte reaches it, in
    // order, none strobed while it was BUSY. Must fail with LPTOUT an RTS again (nothing printed), and with LPTOUT
    // not waiting on BUSY (strobes ignored).
    CcpRig r;
    REQUIRE(r.ok);
    std::string printed;
    r.machine->serial_card()->lpt().attach([&](uint8_t b) { printed += static_cast<char>(b); }, 2'000, 40);
    r.put_m({{0, "X       TXT", text_file()}});
    r.put_util("pip");
    const std::string o = r.cmd("m:pip lst:=m:x.txt");
    CHECK(o.find("ERROR") == std::string::npos);
    CHECK_EQ(printed.substr(0, 40), std::string("PRINTED BY PIP\r\nON THE LPT\r\nTHE END\r\n"));
    CHECK_EQ(r.machine->serial_card()->lpt().ignored(), 0u);
}

TEST(a_printer_that_honours_select_in_is_selected_and_prints)
{
    // Review round 1's F4: DEVINI and LPTOUT write the LPT's control with SELECT IN asserted ($0C idle, $0D for the
    // strobe), as a PC's driver does, so a printer that honours SELECT IN (lpt=selectin) is selected and prints
    // what PIP sends to LST:. Must fail with control written $04 (the printer deselected, SLCT low, every byte
    // dropped).
    std::string text = read_text(EMU_MACHINE_DIR "/backplane.machine");
    const std::string line = "serial    300-37F  space=io  name=serial  irq  drq  wait=1";
    const size_t at = text.find(line);
    REQUIRE(at != std::string::npos);
    text.insert(at + line.size(), "  lpt=selectin");
    CcpRig r({}, text);
    REQUIRE(r.ok);
    std::string printed;
    r.machine->serial_card()->lpt().attach([&](uint8_t b) { printed += static_cast<char>(b); }, 200, 40);
    r.put_m({{0, "X       TXT", text_file()}});
    r.put_util("pip");
    const std::string o = r.cmd("m:pip lst:=m:x.txt");
    CHECK(o.find("ERROR") == std::string::npos);
    CHECK_EQ(printed.substr(0, 40), std::string("PRINTED BY PIP\r\nON THE LPT\r\nTHE END\r\n"));
}

TEST(with_no_printer_lst_drops_its_bytes_and_doesnt_hang)
{
    // U8: no printer on the LPT (SLCT low): PIP to LST: comes back to the prompt at once, its bytes dropped. Must
    // fail with LPTOUT waiting for the printer.
    CcpRig r;
    REQUIRE(r.ok);
    r.put_m({{0, "X       TXT", text_file()}});
    r.put_util("pip");
    const size_t from = r.out.size();
    r.type("m:pip lst:=m:x.txt\r");
    CHECK(r.until("\r\nA>", ms(3000), from));
}

namespace
{
    /// backplane.machine with `opts` on the serial card's line (com1=nocable, lpt=paperout, ...).
    std::string serial_with(const std::string &opts)
    {
        std::string text = read_text(EMU_MACHINE_DIR "/backplane.machine");
        const std::string line = "serial    300-37F  space=io  name=serial  irq  drq  wait=1";
        const size_t at = text.find(line);
        if (at != std::string::npos)
            text.insert(at + line.size(), "  " + opts);
        return text;
    }

    /// PIP LST:=M:X.TXT on `r`: the emulated ms until the prompt is back (0: not within `budget_ms`).
    unsigned pip_to_lst(CcpRig &r, unsigned budget_ms)
    {
        r.put_m({{0, "X       TXT", text_file()}});
        r.put_util("pip");
        const size_t from = r.out.size();
        r.type("m:pip lst:=m:x.txt\r");
        const uint64_t c0 = r.cpu->cycles();
        if (!r.until("\r\nA>", ms(budget_ms), from))
            return 0;
        return static_cast<unsigned>((r.cpu->cycles() - c0) / ms(1));
    }
}

TEST(lst_drops_its_bytes_at_once_with_a_bare_cable_or_no_paper)
{
    // Review round 1's F2: a cable with nothing at its end (its status inputs pulled up: BUSY, PE, SLCT and not-ERROR
    // high) and a printer out of paper (BUSY, PE, SLCT, ERROR asserted) each read as no printer that can take a byte:
    // PIP to LST: is back at the prompt without waiting out LPTOUT's 768-1,024 ms limit even once. Must fail with
    // LPTOUT looking at SLCT alone (each waits out the limit, then drops the rest: back after a second or more), and
    // with no limit (a hang).
    for (const char *opt : {"lpt=nocable", "lpt=paperout"})
    {
        CcpRig r({}, serial_with(opt));
        REQUIRE(r.ok);
        r.machine->serial_card()->lpt().attach([](uint8_t) {});
        const unsigned took = pip_to_lst(r, 5000);
        std::printf("  %s: PIP LST: back in %u ms\n", opt, took);
        CHECK(took != 0);
        CHECK(took < 700);
    }
}

TEST(a_printer_that_stays_busy_is_given_up_on_and_lst_comes_back)
{
    // Review round 1's F2: a printer on line that takes the first byte and then stays BUSY (for 60 s here): LPTOUT
    // waits out its limit (768-1,024 ms) on the next byte, drops it, and drops the rest at once while it stays BUSY
    // (LPTOFF), so PIP to LST: is back at the prompt within about a second, one byte printed; LST:'s status says
    // ready once given up. Must fail with no limit on the wait (PIP never comes back).
    CcpRig r;
    REQUIRE(r.ok);
    std::string printed;
    r.machine->serial_card()->lpt().attach([&](uint8_t b) { printed += static_cast<char>(b); }, ms(60000), 40);
    const unsigned took = pip_to_lst(r, 5000);
    std::printf("  a printer BUSY for ever: PIP LST: back in %u ms, %zu byte(s) printed\n", took, printed.size());
    CHECK(took != 0);
    CHECK(took >= 700 && took < 2500);
    CHECK_EQ(printed, std::string("P"));
    CHECK(r.phys(SYS_BLOCK_PHYS + sym("LPTOFF")) != 0);
}

TEST(with_no_cable_on_com1_the_machine_boots_to_a_and_con_output_goes_on)
{
    // Review round 1's F1: COM1 with no cable (com1=nocable: CTS, DSR and DCD deasserted, as an open RS-232 input
    // reads) and its flow control on, as SERLINE sets it: TTYPUT doesn't wait for a CTS no far end will assert, so
    // the cold boot's greeting and the A> prompt come out on CON: (its TTY half seen here, as COM1's line sends
    // it). Must fail with CTS honoured regardless of DSR (the boot hangs at its first character).
    CcpRig r({}, serial_with("com1=nocable"));
    REQUIRE(r.ok); // the rig's boot came to A>
    CHECK(!r.com().cable());
    CHECK(r.out.find("OODOS") != std::string::npos);
    CHECK(r.out.find("A>") != std::string::npos);
    CHECK_EQ(r.phys(SYS_BLOCK_PHYS + sym("SERFLOW")), 1); // flow control on all the same
}

// ---- review round 1 ------------------------------------------------------------------------------------

TEST(a_byte_arriving_at_the_flush_s_fifo_reset_is_dropped_and_leaves_no_interrupt_for_deafen)
{
    // Round 1's S1, for the TL16C552A: a byte that comes inside SR_FLUSH (here as its FCR write, the receive
    // FIFO's reset, is about to run, put there by the test, as a sender a cycle sooner or later would) is
    // dropped with the rest: nothing waits after the flush (ST3, N), and no DEAFEN turns off the USB card's
    // events for the program's open layout-2 area. A flush that drained the FIFO by RBR reads and then wrote
    // FCR without its reset would keep it.
    CcpRig r;
    REQUIRE(r.ok);
    const uint16_t flush = sym("RXFLUSH");
    const uint32_t at = 0xF8000u + (flush - 0xC000u); // block 62's code, physical
    uint16_t fcr_write = 0;
    for (uint16_t i = 0; i < 64 && !fcr_write; ++i)
        if (r.phys(at + i) == 0x8D && r.phys(at + i + 1) == 0x02 && r.phys(at + i + 2) == 0xC3) // STA COM1+FCR
            fcr_write = static_cast<uint16_t>(flush + i);
    REQUIRE(fcr_write != 0);
    bool armed = false, injected = false;
    r.watch = [&](uint16_t pc) {
        if (armed && !injected && pc == fcr_write && r.nb(3) == 62)
            injected = r.com().receive(0x55);
    };
    const size_t from = start(r, "sertest.com", " S012");
    r.com().send_paced("AB"); // for its function 3 (GOT); the other is flushed
    REQUIRE(r.until("\r\nINFO ", ms(3000), from));
    armed = true; // SR_FLUSH's, not the warm boot's before the program
    CHECK_EQ(r.machine->bus().peek(0xC5B0), 0x0F); // USB_IEN: the layout-2 area's events on
    REQUIRE(r.until("\r\nFL ", ms(3000), from));
    r.run(ms(5));
    r.watch = nullptr;
    CHECK(injected);
    CHECK_EQ(r.machine->bus().peek(0xC5B0), 0x0F); // still: no DEAFEN for the flush's byte
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "ST3"), std::string("00 B0")); // nothing waiting; CTS, DSR and DCD
    CHECK_EQ(field(o, "N").substr(0, 4), std::string("0000"));
}

TEST(a_byte_held_with_the_receive_interrupt_off_is_found_by_function_7)
{
    // Round 1's S2: the ring empty, COM1's data interrupt turned off behind OODOS's back (as the monitor's IER 0
    // or a program's write leaves it, not a full ring), and a byte held in the FIFO, which raises nothing:
    // function 7 (TTYIST) looks at the chip itself (TTYPULL, keyed on IER bit 0), so it says $FF and 3 gets
    // the byte; the interrupt is on again, and the line takes a stream after it.
    CcpRig r;
    REQUIRE(r.ok);
    const size_t from = start(r, "sertest.com", " P04");
    r.run(ms(20)); // SERTEST busy, CONIN: on CRT alone: nothing reads TTY now
    r.machine->bus().write(0xC301, 0x00); // IER 0
    REQUIRE(r.com().receive('Q'));
    r.run(100);
    CHECK(!r.com().irq());
    REQUIRE(r.until("\r\nN ", ms(4000), from));
    CHECK_EQ(r.com().ier(), UartChannel::IER_DATA);
    const std::string after = pattern(20, 13);
    r.com().send_paced(after);
    const std::string o = ran(r, from);
    CHECK_EQ(field(o, "N"), sums("Q"));
    CHECK_EQ(field(o, "N2"), sums(after, "2"));
    CHECK_EQ(r.com().overruns(), 0u);
}

int main() { return run_all(); }
