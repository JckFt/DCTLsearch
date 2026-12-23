// The library in a small Qt app without Resolve: a DCTL row like Resolve's cannot be made here (Resolve's own classes),
// so this checks that it loads, finds every Qt function it needs, starts and answers.
#import <Cocoa/Cocoa.h>
#include <dlfcn.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <string>
int main(int argc, char **argv) {
    static char app[256];
    reinterpret_cast<void (*)(void *, int &, char **, int)>(dlsym(RTLD_DEFAULT, "_ZN12QApplicationC1ERiPPci"))(app, argc, argv, 0x050f02);
    void *lib = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL); if (!lib) { printf("%s\n", dlerror()); return 1; }
    auto start = reinterpret_cast<int (*)(const char *)>(dlsym(lib, "DCTLsearchAppStart"));
    std::string server = std::string(argv[2]) + "/s", client = std::string(argv[2]) + "/c";
    printf("start %d", start(server.c_str())); printf(" again %d\n", start(server.c_str()));
    sockaddr_un to{}, me{}; to.sun_family = me.sun_family = AF_UNIX; strcpy(to.sun_path, server.c_str()); strcpy(me.sun_path, client.c_str());
    int fd = socket(AF_UNIX, SOCK_DGRAM, 0); bind(fd, (sockaddr *)&me, sizeof me);
    int bad = 0;
    for (std::string ask : {std::string("state"), std::string("click"), std::string("shot")}) {
        sendto(fd, ask.data(), ask.size(), 0, (sockaddr *)&to, sizeof to);
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.4]];
        char b[2048]; ssize_t n = recv(fd, b, sizeof b, MSG_DONTWAIT);
        printf("%s -> %s\n", ask.c_str(), n < 0 ? "no answer" : std::string(b, n).c_str()); bad += n < 0;
    }
    fflush(stdout); _exit(bad); }
