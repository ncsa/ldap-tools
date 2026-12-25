#!/bin/bash

# Make backups and put files for offsite backup in BACKUP_BASEDIR

INSTALL_DIR='___INSTALL_DIR___'
. "${INSTALL_DIR}"/lib/ds_lib.sh

CMD_CLEANUP_DIR="${INSTALL_DIR}"/bin/cleanup_dir.sh

[[ $DEBUG -eq $YES ]] && set -x


mk_ds389_bkup() {
  _dsconf backup create
}


ensure_backup_basedir() {
  [[ -d "${BACKUP_BASEDIR}" ]] || mkdir -p "${BACKUP_BASEDIR}"
}


compress_bkups() {
  find "${DS_BACKUP_DIR}" -mindepth 1 -maxdepth 1 -type d -printf "%f\0" \
  | while read -r -d ''; do
      _bkup_dn="${REPLY}"
      tar \
        --create \
        --file "${BACKUP_BASEDIR}"/"${_bkup_dn}".tgz \
        --auto-compress \
        --remove-files \
        "${DS_BACKUP_DIR}"/"${_bkup_dn}"
  done
}


clean_bkup_dirs() {
  "${CMD_CLEANUP_DIR}" "${DS_BACKUP_DIR}"
  "${CMD_CLEANUP_DIR}" "${BACKUP_BASEDIR}"
}


###
# MAIN
###

mk_ds389_bkup

ensure_backup_basedir

compress_bkups

clean_bkup_dirs
