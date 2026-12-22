// safari's sandbox lets no one listen on a port, and the system player only takes http. launchd listens on the port and starts
// this for every connection, it carries the bytes to the file safari listens on and back. nothing runs while no video does
#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

#define SOCKET "/private/var/lib/webkit6/data/stream"

static int pass(int from, int to) {
    char bytes[32768];
    ssize_t n = read(from, bytes, sizeof bytes);
    if (n < 0) return errno == EINTR || errno == EAGAIN;
    for (ssize_t at = 0; at < n;) {
        ssize_t sent = write(to, bytes + at, (size_t)(n - at));
        if (sent < 0 && errno == EINTR) continue;
        if (sent < 0 && errno == EAGAIN) {
            struct pollfd room = { to, POLLOUT, 0 };
            poll(&room, 1, 10000);
            continue;
        }
        if (sent <= 0) return 0;
        at += sent;
    }
    return n > 0;
}

int main(void) {
    struct sockaddr_un file = { 0 };
    int out = socket(AF_UNIX, SOCK_STREAM, 0), client_open = 1;
    signal(SIGPIPE, SIG_IGN);
    file.sun_family = AF_UNIX;
    strncpy(file.sun_path, SOCKET, sizeof file.sun_path - 1);
    if (out < 0 || connect(out, (struct sockaddr *)&file, sizeof file) != 0) return 1;
    for (;;) {
        struct pollfd ends[2] = { { client_open ? 0 : -1, POLLIN, 0 }, { out, POLLIN, 0 } };
        int ready = poll(ends, 2, 120000);
        if (ready < 0 && errno == EINTR) continue;
        if (ready <= 0) return 0;
        if (ends[1].revents && !pass(out, 0)) return 0;
        if (client_open && ends[0].revents && !pass(0, out)) {
            // the player hung up its side, what is under way still goes out
            client_open = 0;
            shutdown(out, SHUT_WR);
        }
    }
}
