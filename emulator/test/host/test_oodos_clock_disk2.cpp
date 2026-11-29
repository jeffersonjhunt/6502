/**
 * @file test_oodos_clock_disk2.cpp
 * @brief OOLIB's L1: the Disk II's fields with interrupts off, and the millisecond counter caught up.
 * @copyright Copyright (c) 2024-2026 Jefferson J. Hunt (MIT)
 *
 * The Disk II driver (oodos/sys/disk2.s) turns interrupts off for each field, about 12 ms a sector
 * (the CPU times the bits), and adds that time to the millisecond counter from the disk bytes it read
 * (hw/oolib.md, question 14). Here a PIP from O: and one onto it, against the emulated time: without
 * the catch-up the counter would miss most of the read's ticks. disk2_rig.h's rig, so it needs the
 * owner's sequencer PROM among the fixtures, and exits 77 without it.
 */

#include "harness.h"
#include "oodos_rig.h"
#include "disk2_rig.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <fstream>
#include <string>

using namespace ooe::test;
using namespace oodos_rig;
using namespace oodos_rig::ccp;
using namespace disk2_rig;

namespace
{
    constexpr double TICK = 157500.0 * clock::NATIVE_OSC_DEN / clock::NATIVE_OSC_NUM / 11; // the bridge's tick (N10)
    constexpr double FRAME = double{clock::NATIVE_HZ} * 800 * 525 / 25175000;

    uint32_t word32(Rig &r, uint32_t a)
    {
        return r.phys(a) | r.phys(a + 1) << 8 | r.phys(a + 2) << 16 | static_cast<uint32_t>(r.phys(a + 3)) << 24;
    }

    /// A command line, and the clocks over it against the cycles: the ms counter printed, the frame counter within
    /// two frames (a field is shorter than a frame: none is lost).
    void timed(Dr &r, const std::string &line)
    {
        const uint64_t c0 = r.cpu->cycles();
        const uint32_t m0 = ms_count(r), f0 = word32(r, SYS_BLOCK_PHYS + sym("FRAMES"));
        const std::string o = r.c(line);
        CHECK(o.find("Error") == std::string::npos);
        const double want = static_cast<double>(r.cpu->cycles() - c0) / TICK;
        const double fwant = static_cast<double>(r.cpu->cycles() - c0) / FRAME;
        const double got = ms_count(r) - m0, fgot = word32(r, SYS_BLOCK_PHYS + sym("FRAMES")) - f0;
        std::printf("  %s: %.0f ms counted, %.1f in the cycles (%.2f%% off); %.0f frames, %.1f\n", line.c_str(), got,
                    want, 100 * (got - want) / want, fgot, fwant);
        CHECK(want > 1000);
        // The ms are a record only (review r1's T8): the counter is the bridge's, counting the cycles whatever OODOS
        // does, so a check of it couldn't fail. The frames are OODOS's count, and checked.
        CHECK(std::abs(fgot - fwant) <= 2);
    }
} // namespace

TEST(a_disk_ii_read_keeps_exact_time)
{
    // O4 (N10): the driver masks interrupts for each sector field. The bridge counts every millisecond meanwhile
    // (printed as a record: it was the catch-up's half a percent); the frame counter, OODOS's, keeps time through it.
    Dr r;
    REQUIRE(r.ok);
    timed(r, "pip m:=o:pattern.bin");
    CHECK(m_data(r, 0, "PATTERN BIN") == records(gen(20000, 5))); // and read right
}

TEST(a_disk_ii_write_keeps_exact_time)
{
    // O4 (N10), a write: the frames keep time too.
    Dr r(true, true, {{0, "X       BIN", gen(5120, 11)}});
    REQUIRE(r.ok);
    timed(r, "pip o:=m:x.bin");
}

TEST(a_disk_ii_write_keeps_up_under_a_full_budget_frame_hook)
{
    // A frame hook of 8,000 cycles, its budget, runs with interrupts on, so it can cover a sector's D5
    // as it goes by while the driver searches for it, and a turn is about 12 frames, so it may cover it
    // again a turn later; D2WSEC tries for about 6 turns. L1TEST K: 16 writes of 1 KB to O: with the
    // hook set, each after the drive has stopped (1.1 s) and 1 ms later than the last, so the hook
    // meets the track at 16 phases of a frame. The last pass's file is read back and compared.
    Dr r;
    REQUIRE(r.ok);
    const std::string o = r.go("l1test.com", " K", ms(120000));
    CHECK_EQ(field(o, "FHOOK"), std::string("00 00"));
    unsigned passes = 0;
    for (size_t at = o.find("\nK "); at != std::string::npos; at = o.find("\nK ", at + 1), ++passes)
        std::printf("  %s\n", o.substr(at + 1, o.find('\r', at) - at - 1).c_str());
    CHECK_EQ(passes, 16u);
    CHECK_EQ(field(o, "KERR"), std::string("00 00")); // every delete, make, write and close as it should be
    CHECK_EQ(field(o, "KREAD"), std::string("00 00")); // the last pass's 8 records read back as written
}

TEST(a_disk_ii_read_with_an_event_area_open_reads_right)
{
    // North bridge revision 4 (the plan's risk 1): with an event area open the bridge's mirror takes the bus 5
    // cycles each ms (DMA channel 7) whatever the CPU's interrupt flag, so it lands inside the driver's timed read
    // loops; the writes run with the DMA master off (D2WSEC), the reads with it on. L1TEST KA: K's 16 passes of
    // writes to O: under the full-budget frame hook with a layout-1 area open, then the last pass's file read back
    // and compared (FT_OPEN maps the area, so the mirror runs from the first pass to the warm boot).
    Dr r;
    REQUIRE(r.ok);
    const std::string o = r.go("l1test.com", " KA", ms(120000));
    CHECK_EQ(field(o, "KERR"), std::string("00 00"));
    CHECK_EQ(field(o, "KREAD"), std::string("00 00")); // read back as written, the mirror running
}

TEST(a_paced_stream_during_a_disk_ii_read_loses_nothing_rts_holding_it_over_each_field)
{
    // U4: 200 bytes at 19,200 from a sender that honours RTS, begun as the driver masks its first field (a sector
    // with interrupts off, 12-16 ms, more than COM1's 16-byte FIFO holds at 19,200: 23 bytes): D2MASK drops RTS for
    // each field and D2UNM raises it, so all 200 are sent and none overruns COM1's FIFO, and the file reads right
    // (what came is the console's, PIP's break check dropping it, then the warm boot's flush). Must fail with
    // D2MASK leaving RTS up (bytes lost while the interrupts are off).
    Dr r;
    REQUIRE(r.ok);
    const uint16_t d2mask = sym("D2MASK");
    bool masked = false, held = false;
    r.watch = [&](uint16_t pc) {
        masked = masked || (pc == d2mask && r.nb(2) == 30);
        held = held || (masked && !r.com().rts());
    };
    const size_t from = r.out.size();
    r.type("pip m:=o:pattern.bin\r");
    for (int i = 0; i < 20000 && !masked; ++i)
        r.run(1000);
    if (!masked)
        r.tail();
    REQUIRE(masked);
    std::string data;
    for (unsigned i = 0; i < 200; ++i)
        data += static_cast<char>('A' + i % 26); // no ^C, which PIP's break check would take for one
    r.com().send_paced(data, 0, true);
    CHECK(r.until("\r\nA>", ms(20000), from));
    r.watch = nullptr;
    CHECK_EQ(r.com().paced_waiting(), 0u);
    CHECK_EQ(r.com().overruns(), 0u);
    CHECK(held);
    CHECK(m_data(r, 0, "PATTERN BIN") == records(gen(20000, 5))); // and read right
}

TEST(a_paced_stream_on_com2_during_a_disk_ii_read_loses_nothing_rts_holding_it_over_each_field)
{
    // Review round 1's F3: the same on COM2 with its flow control on (SERFLOW2 set as function 85's SR_SETLINE
    // sets it, here by the test as the read's first field is masked): D2MASK drops COM2's RTS for each field too and
    // D2UNM raises it, so a sender that honours RTS sends all 200 bytes and none overruns COM2's FIFO; the file reads
    // right. Must fail with D2MASK leaving COM2's RTS up.
    Dr r;
    REQUIRE(r.ok);
    const uint16_t d2mask = sym("D2MASK");
    const uint32_t flow = SYS_BLOCK_PHYS + sym("SERFLOW");
    REQUIRE(r.phys(flow) == 1);     // COM1's on (SERLINE's)
    REQUIRE(r.phys(flow + 1) == 0); // COM2's off (SERLINE2's)
    bool masked = false, held = false;
    r.watch = [&](uint16_t pc) {
        if (pc == d2mask && r.nb(2) == 30 && !masked)
        {
            r.poke(flow + 1, std::vector<uint8_t>{1}); // COM2's flow control on, before the first field's D2MASK
            masked = true;
        }
        held = held || (masked && !r.com(1).rts());
    };
    const size_t from = r.out.size();
    r.type("pip m:=o:pattern.bin\r");
    for (int i = 0; i < 20000 && !masked; ++i)
        r.run(1000);
    if (!masked)
        r.tail();
    REQUIRE(masked);
    std::string data;
    for (unsigned i = 0; i < 200; ++i)
        data += static_cast<char>('A' + i % 26);
    r.com(1).send_paced(data, 0, true);
    CHECK(r.until("\r\nA>", ms(20000), from));
    r.watch = nullptr;
    CHECK_EQ(r.com(1).paced_waiting(), 0u);
    CHECK_EQ(r.com(1).overruns(), 0u);
    CHECK(held);
    CHECK(m_data(r, 0, "PATTERN BIN") == records(gen(20000, 5))); // and read right
}

int main()
{
    if (!std::ifstream(P6).good())
    {
        std::printf("  SKIP: no Disk II sequencer PROM among the fixtures\n");
        return 77;
    }
    return run_all();
}
