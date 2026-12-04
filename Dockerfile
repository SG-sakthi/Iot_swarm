# NS-2.35 Build Environment
# Based on Ubuntu 20.04 (Focal Fossa) - last Ubuntu with gcc-9 in default repos
FROM ubuntu:20.04

# Prevent interactive prompts during package installation
ENV DEBIAN_FRONTEND=noninteractive

# Install required build dependencies
RUN apt-get update && apt-get install -y \
    build-essential \
    gcc-9 \
    g++-9 \
    make \
    autoconf \
    automake \
    libx11-dev \
    libxext-dev \
    libxmu-dev \
    libxrender-dev \
    libxt-dev \
    zlib1g-dev \
    perl \
    wget \
    curl \
    patch \
    gawk \
    bison \
    flex \
    git \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Set gcc-9/g++-9 as default compilers
RUN update-alternatives --install /usr/bin/gcc gcc /usr/bin/gcc-9 100 \
    && update-alternatives --install /usr/bin/g++ g++ /usr/bin/g++-9 100 \
    && update-alternatives --install /usr/bin/cc cc /usr/bin/gcc-9 100 \
    && update-alternatives --install /usr/bin/c++ c++ /usr/bin/g++-9 100

# Set working directory
WORKDIR /opt

# Default command
CMD ["/bin/bash"]