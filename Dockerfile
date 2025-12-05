# Dockerfile for Asterisk with PJSIP Support
# Base: Debian for stability and package availability
FROM debian:bookworm-slim

# Install build dependencies and runtime requirements
RUN apt-get update && apt-get install -y \
    # Build tools
    build-essential \
    wget \
    # Asterisk dependencies
    libssl-dev \
    libncurses5-dev \
    libnewt-dev \
    libxml2-dev \
    libsqlite3-dev \
    uuid-dev \
    # Runtime utilities
    tcpdump \
    net-tools \
    && rm -rf /var/lib/apt/lists/*

# Asterisk version
ENV ASTERISK_VERSION=20.10.0

# Download and build Asterisk
WORKDIR /usr/src
RUN wget https://downloads.asterisk.org/pub/telephony/asterisk/asterisk-${ASTERISK_VERSION}.tar.gz && \
    tar -xzf asterisk-${ASTERISK_VERSION}.tar.gz && \
    cd asterisk-${ASTERISK_VERSION} && \
    # Configure with PJSIP support
    ./configure --with-pjproject-bundled --with-jansson-bundled && \
    # Select modules to build (menuselect)
    make menuselect.makeopts && \
    # Enable required modules
    menuselect/menuselect \
        --enable res_pjsip \
        --enable chan_pjsip \
        --enable codec_ulaw \
        --enable codec_alaw \
        --enable app_dial \
        --enable pbx_config \
        menuselect.makeopts && \
    # Build and install
    make -j$(nproc) && \
    make install && \
    make samples && \
    # Cleanup build files
    cd / && \
    rm -rf /usr/src/asterisk-${ASTERISK_VERSION}*

# Create asterisk user and group for security
RUN groupadd -r asterisk && \
    useradd -r -g asterisk -d /var/lib/asterisk -s /bin/bash asterisk && \
    chown -R asterisk:asterisk /var/lib/asterisk /var/log/asterisk /var/spool/asterisk /var/run/asterisk

# Create directory for configuration files
RUN mkdir -p /etc/asterisk && \
    chown -R asterisk:asterisk /etc/asterisk

# Expose SIP signaling port (UDP)
EXPOSE 5060/udp

# Expose RTP media ports (UDP)
EXPOSE 10000-20000/udp

# Copy entrypoint script
COPY docker/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# Set working directory
WORKDIR /etc/asterisk

# Run as asterisk user
USER asterisk

# Start Asterisk in foreground mode
ENTRYPOINT ["/entrypoint.sh"]
CMD ["-f", "-vvv"]
