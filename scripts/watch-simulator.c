// Watches the memory of a Mac while the UI tests run in a Simulator:
//
//     clang -O2 -o /tmp/watch-simulator scripts/watch-simulator.c
//     sudo nice -n -20 /tmp/watch-simulator <log file>
//
// A phone ends an app that takes too much memory. A Simulator does not: the
// whole machine stops answering within seconds, the job is cancelled at its
// limit and leaves no log. So this looks four times a second. It notes how
// much memory is left and who holds most of it. The app, or a process of the
// Simulator, that grows past its limit is stopped, sampled and ended.

#include <libproc.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/sysctl.h>
#include <time.h>
#include <unistd.h>

#define MB (1024.0 * 1024.0)
#define MOST_PROCESSES 8192
#define MOST_PIDS 100000
#define LARGEST 6

static const double appLimitMB = 1500, otherLimitMB = 3000;

struct process {
    int pid;
    double footprintMB, cpuSeconds;
};

static FILE *journal;
static bool seen[MOST_PIDS], isApp[MOST_PIDS], isSimulated[MOST_PIDS], ended[MOST_PIDS];
static double firstSeen[MOST_PIDS];
static mach_timebase_info_data_t timebase;

static double secondsNow(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return now.tv_sec + now.tv_nsec / 1e9;
}

static void stamp(void) {
    struct timespec now;
    clock_gettime(CLOCK_REALTIME, &now);
    char text[16];
    strftime(text, sizeof text, "%H:%M:%S", localtime(&now.tv_sec));
    fprintf(journal, "%s.%d ", text, (int)(now.tv_nsec / 100000000));
}

/// Pages nobody has to write out first, as a part of the machine's memory.
static double freeMemory(double *wiredMB, double *compressedMB) {
    vm_statistics64_data_t pages;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)&pages, &count) != KERN_SUCCESS) return -1;
    uint64_t total = 0;
    size_t size = sizeof total;
    sysctlbyname("hw.memsize", &total, &size, NULL, 0);
    double page = (double)vm_kernel_page_size;
    *wiredMB = pages.wire_count * page / MB;
    *compressedMB = pages.compressor_page_count * page / MB;
    return (pages.free_count + pages.external_page_count + pages.purgeable_count) * page / (double)total;
}

static int byFootprint(const void *left, const void *right) {
    double a = ((const struct process *)left)->footprintMB, b = ((const struct process *)right)->footprintMB;
    return a < b ? 1 : a > b ? -1 : 0;
}

static const char *nameOf(int pid) {
    static char path[PROC_PIDPATHINFO_MAXSIZE];
    if (proc_pidpath(pid, path, sizeof path) <= 0) return "?";
    const char *slash = strrchr(path, '/');
    return slash ? slash + 1 : path;
}

static int listProcesses(struct process *list) {
    static int pids[MOST_PROCESSES];
    int count = proc_listallpids(pids, sizeof pids), kept = 0;
    for (int index = 0; index < count; index++) {
        int pid = pids[index];
        if (pid <= 0 || pid >= MOST_PIDS) continue;
        if (!seen[pid]) {
            seen[pid] = true;
            firstSeen[pid] = secondsNow();
        }
        // A process that is just starting can still carry its parent's path.
        if (!isApp[pid] && secondsNow() - firstSeen[pid] < 3) {
            char path[PROC_PIDPATHINFO_MAXSIZE] = "";
            int length = proc_pidpath(pid, path, sizeof path);
            const char *end = "/Prism.app/Prism";
            isApp[pid] = length >= (int)strlen(end) && strcmp(path + length - strlen(end), end) == 0;
            isSimulated[pid] = strstr(path, "/CoreSimulator/") != NULL;
        }
        struct rusage_info_v4 usage;
        if (proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&usage) != 0) continue;
        double ticks = (double)(usage.ri_user_time + usage.ri_system_time);
        list[kept++] = (struct process){
            pid, usage.ri_phys_footprint / MB, ticks * timebase.numer / timebase.denom / 1e9
        };
    }
    return kept;
}

/// Stops the process first, so that it no longer grows while it is looked at.
static void endProcess(struct process process) {
    ended[process.pid] = true;
    kill(process.pid, SIGSTOP);
    stamp();
    fprintf(journal, "%s (pid %d) holds %.0f MB: sampled and ended\n", nameOf(process.pid), process.pid,
            process.footprintMB);
    fflush(journal);
    char command[512];
    snprintf(command, sizeof command,
             "sample %d 1 -mayDie -file /tmp/playit-sample-%d.txt > /dev/null 2>&1;"
             "vmmap -summary %d > /tmp/playit-vmmap-%d.txt 2>&1", process.pid, process.pid, process.pid, process.pid);
    if (system(command) != 0) fprintf(journal, "    it could not be sampled\n");
    kill(process.pid, SIGKILL);
}

int main(int argc, char **argv) {
    if (argc != 2 || !(journal = fopen(argv[1], "a"))) {
        fprintf(stderr, "Usage: watch-simulator <log file>\n");
        return 2;
    }
    setvbuf(journal, NULL, _IOLBF, 0);
    mach_timebase_info(&timebase);
    static struct process list[MOST_PROCESSES];
    double lastEntry = 0;
    while (true) {
        double now = secondsNow(), wiredMB = 0, compressedMB = 0, left = freeMemory(&wiredMB, &compressedMB);
        int count = listProcesses(list);
        qsort(list, count, sizeof list[0], byFootprint);
        bool appStarts = false;
        for (int index = 0; index < count; index++)
            if (isApp[list[index].pid] && now - firstSeen[list[index].pid] < 15) appStarts = true;
        // Often while the app starts or memory runs short, else every 10 s.
        if (now - lastEntry >= (appStarts ? 0.5 : left < 0.15 ? 1 : 10)) {
            lastEntry = now;
            double load[3] = {0};
            getloadavg(load, 3);
            stamp();
            fprintf(journal, "load %.0f, %d processes, %.0f%% of memory free, %.0f MB wired, %.0f MB compressed\n",
                    load[0], count, left * 100, wiredMB, compressedMB);
            for (int index = 0; index < count; index++) {
                struct process process = list[index];
                if (index >= LARGEST && !isApp[process.pid]) continue;
                if (appStarts && left >= 0.15 && !isApp[process.pid]) continue;
                fprintf(journal, "    %-28s pid %-6d %6.0f MB, %.1f s of processor\n", nameOf(process.pid),
                        process.pid, process.footprintMB, process.cpuSeconds);
            }
        }
        for (int index = 0; index < count; index++) {
            struct process process = list[index];
            bool tooLarge = isApp[process.pid] ? process.footprintMB > appLimitMB
                                               : isSimulated[process.pid] && process.footprintMB > otherLimitMB;
            if (tooLarge && !ended[process.pid]) endProcess(process);
        }
        usleep(250000);
    }
}
