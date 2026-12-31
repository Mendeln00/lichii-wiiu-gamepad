// Plays recorded picture sizes and 10 ms audio chunks through Toffee's own SerialWriteQueue, over a
// simulated USB link of a given speed. Reports in which order the audio chunks arrive and how often the
// firmware's audio buffer would run dry.
//
// Time is virtual, so a run takes well under a second. The audio buffer follows audio_stream.cpp of
// Toffee c40fd91. Its three values are 7 chunks, starts at 3, catches up from 6; "7,3,6" by default.
//
//   toffee_queue_probe <pictures.txt> <link KB/s> <audio payload bytes per 10 ms> [seconds] [buffer] [order.txt]
//
// pictures.txt: one picture size in bytes per line, sent at 59.94 per second and repeated from the start.
// order.txt: receives, for every 10 ms, the number of the audio chunk the bridge would send, -1 for none.

#include "common/drh_record.h"
#include "common/record.h"
#include "serial_write_queue.h"
#include <QCoreApplication>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <deque>
#include <fstream>
#include <utility>
#include <vector>

namespace {
constexpr double PicturePeriodUs = 1e6 / 59.94;
constexpr double ChunkUs = 10000;
size_t BufferChunks = 7, PrimeChunks = 3, CatchUpChunks = 6;

// Takes one block at a time, like NativeSerialWriter, and reports it written once the link carried it.
class Link : public QIODevice {
  public:
    explicit Link(double bytesPerUs) : bytesPerUs_(bytesPerUs) { open(QIODevice::WriteOnly | QIODevice::Unbuffered); }
    qint64 bytesToWrite() const override { return block_.size(); }
    double now = 0, start = 0;
    QByteArray block_;
    double doneAt() const { return start + double(block_.size()) / bytesPerUs_; }
    double bytesPerUs_;

  protected:
    qint64 readData(char*, qint64) override { return -1; }
    qint64 writeData(const char* data, qint64 size) override
    {
        block_ = QByteArray(data, size);
        start = now;
        return size;
    }
};

// The bridge: when a picture is reported as sent, and the audio buffer of audio_stream.cpp.
struct Bridge {
    std::deque<uint32_t> buffer;
    std::deque<std::pair<double, uint32_t>> done;
    double nextSlot = 0;
    bool primed = false;
    unsigned received = 0, swapped = 0, dropped = 0, underruns = 0, silent = 0, doubled = 0, held = 0;
    double waiting = 0;
    unsigned played = 0;
    long lastReceived = -1, lastPlayed = -1;
    std::vector<long> order;

    void receive(uint8_t type, uint32_t sequence, double now)
    {
        if (type == VIDEO_FRAME)
        {
            const double sent = std::max(now, nextSlot);
            held += nextSlot > 0 && now > nextSlot; // the bridge had nothing new to show in this slot
            nextSlot = std::max(nextSlot, now) + PicturePeriodUs;
            done.push_back({sent + 2000, sequence});
            return;
        }
        ++received;
        swapped += long(sequence) < lastReceived;
        lastReceived = std::max(lastReceived, long(sequence));
        if (buffer.size() == BufferChunks)
            ++dropped;
        else
            buffer.push_back(sequence);
    }
    void play()
    {
        if (!primed && buffer.size() >= PrimeChunks)
            primed = true;
        if (primed && buffer.empty())
        {
            primed = false;
            ++underruns;
        }
        if (!primed)
        {
            order.push_back(-1);
            silent += lastPlayed >= 0;
            return;
        }
        waiting += double(buffer.size());
        ++played;
        doubled += buffer.size() >= CatchUpChunks;
        for (size_t count = buffer.size() >= CatchUpChunks ? 2 : 1; count; --count)
        {
            lastPlayed = buffer.front();
            order.push_back(lastPlayed);
            buffer.pop_front();
        }
    }
};

QByteArray record(uint8_t type, uint32_t sequence, int bytes)
{
    const QByteArray payload(bytes, '\0');
    QByteArray out(int(RECORD_HEADER_SIZE) + bytes, Qt::Uninitialized);
    record_encode(reinterpret_cast<uint8_t*>(out.data()), "TVU1", type, sequence, payload.constData(), size_t(bytes));
    return out;
}
} // namespace

int main(int argc, char** argv)
{
    QCoreApplication app(argc, argv);
    if (argc < 4)
    {
        std::fprintf(stderr, "toffee_queue_probe <pictures.txt> <link KB/s> <audio payload bytes> [seconds] [buffer] [order.txt]\n");
        return 2;
    }
    std::vector<int> pictures;
    std::ifstream file(argv[1]);
    for (int size; file >> size;)
        pictures.push_back(size);
    const int audioBytes = std::atoi(argv[3]);
    const double end = (argc > 4 ? std::atof(argv[4]) : 240) * 1e6;
    if (argc > 5 && std::sscanf(argv[5], "%zu,%zu,%zu", &BufferChunks, &PrimeChunks, &CatchUpChunks) != 3)
        return 2;
    if (pictures.empty() || audioBytes <= 0)
        return 2;

    Link link(std::atof(argv[2]) * 1000 / 1e6);
    SerialWriteQueue queue(link);
    Bridge bridge;
    double nextPicture = 0, nextAudio = 3000, nextPlay = 5000;
    uint32_t picture = 0, audio = 0;
    qint64 completed = -1;

    // Splits the byte stream into records, with the time the last byte of each one arrived.
    std::vector<uint8_t> partial;
    auto deliver = [&](const QByteArray& block, double start) {
        for (qsizetype i = 0; i < block.size(); ++i)
        {
            partial.push_back(uint8_t(block[i]));
            if (partial.size() < RECORD_HEADER_SIZE ||
                partial.size() < RECORD_HEADER_SIZE + record_get_u32(partial.data() + 12))
                continue;
            bridge.receive(partial[4], record_get_u32(partial.data() + 8), start + double(i + 1) / link.bytesPerUs_);
            partial.clear();
        }
    };

    for (double now = 0; now < end;)
    {
        const double blockDone = link.block_.isEmpty() ? end : link.doneAt();
        const bool credit = qint64(picture) <= completed + MAX_OUTSTANDING_RECORDS;
        const double acknowledged = bridge.done.empty() ? end : bridge.done.front().first;
        const double pictureAt = credit ? std::max(nextPicture, now) : end;
        now = std::min({blockDone, acknowledged, pictureAt, nextAudio, nextPlay, end});
        link.now = now;
        if (now == blockDone)
        {
            const QByteArray block = std::exchange(link.block_, {});
            deliver(block, link.start);
            emit link.bytesWritten(block.size());
            QCoreApplication::sendPostedEvents();
        } else if (now == acknowledged)
        {
            completed = bridge.done.front().second;
            bridge.done.pop_front();
        } else if (now == nextAudio)
        {
            queue.enqueue(record(AUDIO_DATA_ADPCM, audio++, audioBytes), -1, true);
            nextAudio += ChunkUs;
        } else if (now == nextPlay)
        {
            bridge.play();
            nextPlay += ChunkUs;
        } else if (now == pictureAt)
        {
            queue.enqueue(record(VIDEO_FRAME, picture, std::max(pictures[picture % pictures.size()], int(DRH_RECORD_OVERHEAD))));
            ++picture;
            nextPicture = std::max(nextPicture + PicturePeriodUs, now - PicturePeriodUs);
        }
        if (!queue.error().isEmpty())
        {
            std::fprintf(stderr, "queue: %s\n", qPrintable(queue.error()));
            return 1;
        }
    }
    if (argc > 6)
    {
        std::ofstream order(argv[6]);
        for (long chunk : bridge.order)
            order << chunk << '\n';
    }
    const double minutes = end / 60e6;
    std::printf("link=%s audio=%d buffer=%zu,%zu,%zu fps=%.1f out_of_order=%.0f/min underruns=%.1f/min "
                "silent=%.0f ms/min dropped=%.1f/min caught_up=%.1f/min waiting=%.0f ms held=%.0f/min\n",
                argv[2], audioBytes, BufferChunks, PrimeChunks, CatchUpChunks, picture / (end / 1e6),
                bridge.swapped / minutes, bridge.underruns / minutes, bridge.silent * 10 / minutes,
                bridge.dropped / minutes, bridge.doubled / minutes,
                bridge.played ? bridge.waiting / bridge.played * 10 : 0, bridge.held / minutes);
    return 0;
}
