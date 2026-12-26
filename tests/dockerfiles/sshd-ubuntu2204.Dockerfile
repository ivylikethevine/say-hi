# The oldest Ubuntu LTS in support as an sshd target: 22.04, whose fish 3.3.1
# is hi's fish floor, with the four shells hi has a prompt for and a `hitest`
# user whose login shell the shared entrypoint rewrites from $LOGIN_SHELL -
# the same contract sshd-debian.Dockerfile has, so ssh_oldest_test.sh drives
# it with the ssh suite's case runners.
#
# entrypoint.sh is generated per build context by test_lib.sh's
# _hi_sshd_entrypoint - it carries the throwaway pubkey and the sshd flags, so
# it cannot be checked in beside this file.
FROM ubuntu:22.04@sha256:f8094bc50f643efc04935a4bc01e4050c7e117cfaefc6653c8215aa876f7762f
RUN apt-get update && apt-get install -y --no-install-recommends \
      openssh-server bash dash zsh fish \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /run/sshd \
    && useradd -m -s /bin/bash hitest
COPY entrypoint.sh /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
