FROM alpine:3.25

# Fail a RUN if any command of a pipe fails (busybox ash supports pipefail).
SHELL ["/bin/ash", "-o", "pipefail", "-c"]

# Only what is used: the SSH server (with its built-in SFTP), ssh-keygen for
# host keys, the NFS server, bash for the entrypoint and admin shell, sudo.
# Packages are not version-pinned: the alpine:3.25 branch only gets security
# fixes, and exact apk versions are removed from the mirrors when updated.
# hadolint ignore=DL3018
RUN apk add --no-cache \
    openssh-server \
    openssh-keygen \
    nfs-utils \
    bash \
    sudo

# Admin user: owns /shared, logs in with a key, can use sudo with a password
# (set ADMIN_PASSWORD or ADMIN_PASSWORD_FILE at run time to enable sudo).
ARG ADMIN_NAME=admin
ARG ADMIN_UID=1001
ARG ADMIN_GID=1001

RUN addgroup -g "${ADMIN_GID}" "${ADMIN_NAME}" && \
    adduser -D -u "${ADMIN_UID}" -G "${ADMIN_NAME}" -s /bin/bash "${ADMIN_NAME}" && \
    echo "${ADMIN_NAME} ALL=(ALL) ALL" > "/etc/sudoers.d/${ADMIN_NAME}" && \
    chmod 0440 "/etc/sudoers.d/${ADMIN_NAME}"

# Restricted user: no shell, read-only SFTP, and the identity NFS clients
# are mapped to.
ARG USER_NAME=std
ARG PUID=1000
ARG PGID=100

RUN if ! getent group "${PGID}" >/dev/null; then \
        addgroup -g "${PGID}" "${USER_NAME}"; \
    fi && \
    adduser -D -u "${PUID}" -G "$(getent group "${PGID}" | cut -d: -f1)" \
        -s /sbin/nologin "${USER_NAME}"

# Shared directory, writable by admin only.
RUN mkdir -p /shared && \
    chown "${ADMIN_UID}:${ADMIN_GID}" /shared && \
    chmod 755 /shared

# SSH directories for both users (put authorized_keys in them).
RUN for u in "${ADMIN_NAME}" "${USER_NAME}"; do \
        mkdir -p "/home/$u/.ssh" && \
        chmod 700 "/home/$u/.ssh" && \
        chown "$u:$(id -gn "$u")" "/home/$u/.ssh"; \
    done

# Hardened SSH configuration. No host keys are baked into the image: they are
# generated on first start (see entrypoint.sh).
COPY sshd_hardening.conf /etc/ssh/sshd_config.d/00-hardening.conf
RUN sed -i \
        -e "s/__ADMIN_USER__/${ADMIN_NAME}/g" \
        -e "s/__STD_USER__/${USER_NAME}/g" \
        /etc/ssh/sshd_config.d/00-hardening.conf && \
    chmod 644 /etc/ssh/sshd_config.d/00-hardening.conf && \
    rm -f /etc/ssh/ssh_host_*_key /etc/ssh/ssh_host_*_key.pub && \
    mkdir -p /etc/ssh/hostkeys && chmod 700 /etc/ssh/hostkeys

# User names for the entrypoint (build args are not visible at run time).
RUN printf 'ADMIN_NAME=%s\nUSER_NAME=%s\n' "${ADMIN_NAME}" "${USER_NAME}" > /etc/gamefs.env

COPY entrypoint.sh /entrypoint.sh
RUN chmod 755 /entrypoint.sh

# 2222: SSH/SFTP (sshfs). 2049: NFSv4.
EXPOSE 2222 2049

VOLUME ["/shared"]

ENTRYPOINT ["/entrypoint.sh"]
