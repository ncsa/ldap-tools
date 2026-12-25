#!/usr/bin/bash

INSTALL_DIR='___INSTALL_DIR___'
. "${INSTALL_DIR}"/lib/ds_lib.sh

CMD_CLEANUP_DIR="${INSTALL_DIR}"/bin/cleanup_dir.sh

"${CMD_CLEANUP_DIR}" "${POST_LOG_DIR}"
