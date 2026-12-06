#ifndef NIXOS_FLEET_WOL_H
#define NIXOS_FLEET_WOL_H

#include <arpa/inet.h>
#include <netinet/in.h>
#include <stdint.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static inline int fleetWolHexNibble(char ch) {
    if (ch >= '0' && ch <= '9') return ch - '0';
    if (ch >= 'a' && ch <= 'f') return 10 + (ch - 'a');
    if (ch >= 'A' && ch <= 'F') return 10 + (ch - 'A');
    return -1;
}

/* Sends a Wake-on-LAN UDP datagram decoded from hexPayload to ipv4Address:port.
   Returns the number of bytes sent, or a negative code on invalid input or socket failure. */
static inline int fleetWolSendHexPacket(const char *ipv4Address, int port, const char *hexPayload) {
    if (!ipv4Address || !*ipv4Address || !hexPayload || port <= 0 || port > 65535) return -1;
    size_t hexLength = strlen(hexPayload);
    if (hexLength == 0 || (hexLength % 2) != 0 || hexLength > 512) return -2;
    size_t payloadLength = hexLength / 2;
    unsigned char payload[256];
    for (size_t i = 0; i < payloadLength; i++) {
        int hi = fleetWolHexNibble(hexPayload[i * 2]);
        int lo = fleetWolHexNibble(hexPayload[i * 2 + 1]);
        if (hi < 0 || lo < 0) return -3;
        payload[i] = (unsigned char)((hi << 4) | lo);
    }
    struct sockaddr_in destination;
    memset(&destination, 0, sizeof(destination));
    destination.sin_family = AF_INET;
    destination.sin_port = htons((uint16_t)port);
    if (inet_pton(AF_INET, ipv4Address, &destination.sin_addr) != 1) return -4;
    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) return -5;
    int broadcast = 1;
    if (setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &broadcast, (socklen_t)sizeof(broadcast)) != 0) {
        close(fd);
        return -6;
    }
    ssize_t sent = sendto(fd, payload, payloadLength, 0, (const struct sockaddr *)&destination, (socklen_t)sizeof(destination));
    close(fd);
    return sent == (ssize_t)payloadLength ? (int)sent : -7;
}

#endif
