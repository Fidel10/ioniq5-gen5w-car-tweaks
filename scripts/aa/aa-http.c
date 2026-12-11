#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>
#include <arpa/inet.h>
#include <sys/socket.h>
int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: %s GET|POST /path\n", argv[0]); return 2; }
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) { perror("socket"); return 1; }
    struct sockaddr_in a; memset(&a, 0, sizeof a);
    a.sin_family = AF_INET; a.sin_port = htons(8090);
    inet_pton(AF_INET, "127.0.0.1", &a.sin_addr);
    if (connect(fd, (struct sockaddr *)&a, sizeof a) < 0) { perror("connect"); return 1; }
    char req[1024];
    int n = snprintf(req, sizeof req,
        "%s %s HTTP/1.0\r\nHost: 127.0.0.1\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
        argv[1], argv[2]);
    if (write(fd, req, n) != n) { perror("write"); return 1; }
    char buf[2048]; ssize_t r; int code = -1;
    while ((r = read(fd, buf, sizeof buf)) > 0) {
        if (code < 0) { const char *sp = strchr(buf, ' '); if (sp) code = atoi(sp + 1); }
        fwrite(buf, 1, r, stdout);
    }
    close(fd);
    return (code == 200) ? 0 : 1;
}
