#!/bin/bash

### USER - CHECK THESE ARE VALID FOR THIS HOST
CERTBOT=/bin/certbot
DS389_INSTANCE=ncsa-ldap
LE_CERT_NAME=Server-Cert
SAN_CERT_NAMES=()
#SAN_CERT_NAMES=( ldap.ncsa.illinois.edu )
### END ... USER - CHECK THESE ARE VALID FOR THIS HOST

DATE=$( date +%F_%T )
BKUPDIR=/root/bkup/"${DATE}"
HOST=$( hostname -f )
CERTBASE=/etc/letsencrypt/live/"${HOST}"
KEY="${CERTBASE}"/privkey.pem
CERT="${CERTBASE}"/cert.pem
CHAIN="${CERTBASE}"/chain.pem
FULLCHAIN="${CERTBASE}"/fullchain.pem
P12_BUNDLE=bundle.p12
DIRSRV=/etc/dirsrv/slapd-"${DS389_INSTANCE}"
PK12_PWD_FILE=pk12password
OSSL_PWD_FILE=file:"${PK12_PWD_FILE}"

### from wiki
YES=0
NO=1

VERBOSE=$YES
DEBUG=$YES

# ANSI escape codes for colors
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'  # No Color

err() {
  echo -e "${RED}✗ ERROR: $*${NC}"
}

success() {
  echo -e "${GREEN}✓ $*${NC}"
}

die() {
  err "$*"
  echo "from (${BASH_SOURCE[1]} [${BASH_LINENO[0]}] ${FUNCNAME[1]})"
  kill 0
  exit 99
}
### END from wiki


mk_backup() {
  mkdir -p "${BKUPDIR}"
  certutil -L -d "${DIRSRV}" >"${BKUPDIR}"/certutil.out
  cp -a /etc/letsencrypt "${BKUPDIR}"/letsencrypt
  cp -a "${DIRSRV}" "${BKUPDIR}"/slapd-"${DS389_INSTANCE}"
}


mk_pk12_pwd() {
  [[ -f "${PK12_PWD_FILE}" ]] && return
  dd if=/dev/urandom bs=1 count=200 \
  | tr -dc 'a-zA-Z0-9~!@#$%^&*_-' \
  > "${PK12_PWD_FILE}"
}


mk_new_DB() {
  rm -f "${DIRSRV}"/key*.db "${DIRSRV}"/cert*.db "${DIRSRV}"/secmod*.db
  certutil -N -d "${DIRSRV}" -f "${DIRSRV}"/pwdfile.txt
  chown nobody "${DIRSRV}"/*.db
}


get_cert() {
  local _cert_san_names
  local -a _cert_san_opts
  for name in "${SAN_CERT_NAMES[@]}" ; do
    _cert_san_opts+=( '-d' "${name}" )
  done
  echo "${CERTBOT}" certonly \
    --standalone \
    --cert-name "${HOST}" \
    --non-interactive \
    -d "${HOST}" \
    "${_cert_san_opts[@]}" \
    --pre-hook /etc/letsencrypt/renewal-hooks/pre/01_open_firewall_port_80.sh \
    --post-hook /etc/letsencrypt/renewal-hooks/post/99_close_firewall_port_80.sh
}


mk_bundle() {
  # bundles the new cert, key, and chain
  # will be prompted for a password
  openssl pkcs12 -export \
    -in "${CERT}" \
    -inkey "${KEY}" \
    -certfile "${CHAIN}" \
    -name "${LE_CERT_NAME}" \
    -out "${P12_BUNDLE}" \
    -password "${OSSL_PWD_FILE}"
}


import_bundle() {
  pk12util \
    -i "${P12_BUNDLE}" \
    -d "${DIRSRV}" \
    -k "${DIRSRV}"/pwdfile.txt \
    -w "${PK12_PWD_FILE}"
}


get_cn_from_certfile() {
  local _certfile
  _certfile="${1}"
  openssl x509 \
    -subject \
    -noout \
    -in "${_root_ca_fn}" \
    -nameopt multiline \
  | grep commonName \
  | sed 's/.*= //' \
  | tr -c '[a-zA-Z0-9._]-' '_'
}

add_root_ca() {
  local _root_ca_fn _root_part_fn _pfx _root_cn _intermediate_part_fn _intermediate_cn
  _root_ca_fn="${CERTBASE}"/rootca.pem
  _pfx=fullchain_part

  # get root ca from CERTBASE/fullchain.pem, it's the last section in the file
  rm -f "${_pfx}"*
  csplit \
    --prefix="${_pfx}" \
    "${FULLCHAIN}" \
    "/-----END CERTIFICATE-----/+1" "{*}" \
    --elide-empty-files \
    --quiet
  _root_part_fn=$( ls "${_pfx}"* | tail -1 )
  mv "${_root_part_fn}" "${_root_ca_fn}"

  # add the root ca to the DB
  _root_cn=$( get_cn_from_certfile "${_root_ca_fn}" )
  certutil -A -d "${DIRSRV}" -n "${_root_cn}" -t "CT,," -i "${_root_ca_fn}"

  # also mark the intermediate as trusted
  # intermediate will be the remaining, highest named root_part file
  # since we 'mv'd the root to a new name
  _intermediate_part_fn=$( ls "${_pfx}"* | tail -1 )
  _intermediate_cn=$( get_cn_from_certfile "${_intermediate_part_fn}" )
  certutil -M -d "${DIRSRV}" -n "${_intermediate_cn}" -t "CT,,"
  
  # confirm the new cert is valid
  certutil -V -d "${DIRSRV}" -n "${LE_CERT_NAME}" -u V
}


update_server() {
  ldapmodify -x -D "cn=Directory Manager" -y /root/ldap.RootDNPwd -H ldap://localhost <<EOF
dn: cn=RSA,cn=encryption,cn=config
changetype: modify
replace: nsSSLPersonalitySSL
nsSSLPersonalitySSL: ${LE_CERT_NAME}
EOF
}


restart_server() {
  systemctl restart dirsrv@"${DS389_INSTANCE}"
}


verify_ssl_setup() {
  openssl s_client -connect ${HOST}:636 -showcerts </dev/null 2>/dev/null \
  | openssl x509 -noout -issuer -subject -dates
  for name in "${SAN_CERT_NAMES[@]}" ; do
    openssl s_client -connect ${name}:636 -showcerts </dev/null 2>/dev/null \
  | openssl x509 -noout -issuer -subject -dates
  done
}


test_ldapsearch() {
  ldapsearch -H ldaps://"${HOST}":636 -x -b "" -s base
}


pause_to_fix_trust_flags() {
  certutil -L -d "${DIRSRV}"
  cat <<STOPHERE
STOP HERE and update trust flags

  certutil -M -d "${DIRSRV}" -t "CT,," -n NAMEHERE

  certutil -L -d "${DIRSRV}"
STOPHERE
  exit
}

###
# MAIN
###

set -x

#PHASE_ONE=$YES
PHASE_ONE=$NO

#PHASE_TWO=$YES
PHASE_TWO=$NO

#PHASE_THREE=$YES
PHASE_THREE=$NO

if [[ $PHASE_ONE -eq $YES ]] ; then
  echo 'IN PHASE ONE'
  mk_backup || die 'failed to backup current NSS database'
  mk_pk12_pwd || die 'failed to make pk12 pwd'
  mk_new_DB
  get_cert || die 'failed to get cert'
  mk_bundle || die 'failed to make pk12 bundle'
  import_bundle || die 'failed to import new bundle'
  pause_to_fix_trust_flags
  exit
fi

if [[ $PHASE_TWO -eq $YES ]] ; then
  echo "IN PHASE TWO"
  update_server || die 'error while updating server'
  echo 'Check dse.ldif setting, make sure no quotes'
  echo "  grep nsSSLPersonalitySSL ${DIRSRV}/dse.ldif"
  exit
fi

if [[ $PHASE_THREE -eq $YES ]] ; then
  echo "IN PHASE THREE"
  restart_server || die 'error while restarting server'
  exit
fi

verify_ssl_setup || die 'error verifying ssl setup'
test_ldapsearch || die 'ldapsearch test failed'
