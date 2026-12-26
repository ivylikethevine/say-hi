# The oldest openSUSE Leap in support as an sshd target: 16.0, with bash, zsh
# and fish and a `hitest` user whose login shell the shared entrypoint
# rewrites from $LOGIN_SHELL - the same contract sshd-debian.Dockerfile has,
# so ssh_oldest_test.sh drives it with the ssh suite's case runners.
#
# /etc/ssh is made here, whether or not the package makes it: the entrypoint's
# `ssh-keygen -A` writes the host keys there.
#
# entrypoint.sh is generated per build context by test_lib.sh's
# _hi_sshd_entrypoint - it carries the throwaway pubkey and the sshd flags, so
# it cannot be checked in beside this file.
FROM opensuse/leap:16.0@sha256:709fcfbedc4c14104f43dfcdf601342d947c25051c8f9242bbff7d08965b52b4
# One fixed host in place of cdn.opensuse.org, which redirects files to a
# different mirror per request while ci.yml's e2e harden-runner blocks on a
# fixed list. Removing the openSUSE service drops its repos (openh264 too,
# which nothing here needs) so no refresh restores them.
RUN zypper --non-interactive removeservice openSUSE \
    && zypper --non-interactive addrepo \
      https://ftp.gwdg.de/pub/opensuse/distribution/leap/16.0/repo/oss/x86_64/ oss \
    && zypper --non-interactive install --no-recommends \
      openssh-server shadow zsh fish \
    && zypper clean --all \
    && mkdir -p /etc/ssh \
    && useradd -m -s /bin/bash hitest
COPY entrypoint.sh /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
