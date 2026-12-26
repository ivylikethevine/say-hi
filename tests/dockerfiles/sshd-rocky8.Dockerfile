# The oldest RHEL in support as an sshd target: Rocky Linux 8, whose zsh 5.5.1
# is hi's zsh floor and whose bash is 4.4, with a `hitest` user whose login
# shell the shared entrypoint rewrites from $LOGIN_SHELL - the same contract
# sshd-debian.Dockerfile has, so ssh_oldest_test.sh drives it with the ssh
# suite's case runners.
#
# entrypoint.sh is generated per build context by test_lib.sh's
# _hi_sshd_entrypoint - it carries the throwaway pubkey and the sshd flags, so
# it cannot be checked in beside this file.
FROM rockylinux/rockylinux:8@sha256:e8a49c5403b687db05d4d67333fa45808fbe74f36e683cec7abb1f7d0f2338c6
# One fixed host in place of the mirror list, which hands out a different
# mirror per request while ci.yml's e2e harden-runner blocks on a fixed list.
# The grep fails the build here, by name, if no repo file took the line.
RUN sed -i -e 's/^mirrorlist=/#mirrorlist=/' \
      -e 's|^#baseurl=http://dl.rockylinux.org|baseurl=https://dl.rockylinux.org|' \
      /etc/yum.repos.d/*.repo \
    && grep -l '^baseurl=https://dl.rockylinux.org' /etc/yum.repos.d/*.repo >/dev/null \
    && dnf install -y --setopt=install_weak_deps=False --nodocs \
      openssh-server shadow-utils zsh \
    && dnf clean all \
    && useradd -m -s /bin/bash hitest
COPY entrypoint.sh /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
