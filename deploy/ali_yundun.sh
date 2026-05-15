#!/usr/bin/env sh
# shellcheck disable=SC2034,SC2154

# Deploy certificate to Alibaba Cloud Certificate Management Service
#
# Docs: https://help.aliyun.com/zh/ssl-certificate/developer-reference/api-cas-2020-04-07-uploadusercertificate
#
# Required environment variables:
#   export Ali_Key="ALIACCESSKEY"
#   export Ali_Secret="ALISECRETKEY"
#
# Optional:
#   export DEPLOY_ALI_YUNDUN_CERT_NAME="my_cert_name"
#   If not set, defaults to "<domain>_<YYYYMMDD>" using the certificate expiry date (UTC).

Ali_YUNDUN_API="https://cas.aliyuncs.com/"

ali_yundun_deploy() {
  _cdomain="$1"
  _ckey="$2"
  _ccert="$3"
  _cca="$4"
  _cfullchain="$5"

  _debug _cdomain "$_cdomain"
  _debug _ckey "$_ckey"
  _debug _ccert "$_ccert"
  _debug _cca "$_cca"
  _debug _cfullchain "$_cfullchain"

  # Load shared Alibaba Cloud auth helpers from dnsapi/dns_ali.sh
  dnsapi_ali="$(_findHook "$_cdomain" "$_SUB_FOLDER_DNSAPI" dns_ali)"
  # shellcheck source=/dev/null
  if ! . "$dnsapi_ali"; then
    _err "Error loading file $dnsapi_ali. Please check your API file and try again."
    return 1
  fi

  _prepare_ali_credentials || return 1

  _getdeployconf DEPLOY_ALI_YUNDUN_CERT_NAME
  if [ "$DEPLOY_ALI_YUNDUN_CERT_NAME" ]; then
    _savedeployconf DEPLOY_ALI_YUNDUN_CERT_NAME "$DEPLOY_ALI_YUNDUN_CERT_NAME"
    _cert_name="$DEPLOY_ALI_YUNDUN_CERT_NAME"
  else
    _expiry_raw=$($ACME_OPENSSL_BIN x509 -noout -enddate -in "$_ccert" | cut -d= -f2)
    # _expiry_raw: "Apr 18 00:00:00 2027 GMT"
    _expiry_year=$(echo "$_expiry_raw" | awk '{print $4}')
    _expiry_day=$(echo "$_expiry_raw" | awk '{printf "%02d", $2}')
    case $(echo "$_expiry_raw" | awk '{print $1}') in
      Jan) _expiry_month="01" ;; Feb) _expiry_month="02" ;; Mar) _expiry_month="03" ;;
      Apr) _expiry_month="04" ;; May) _expiry_month="05" ;; Jun) _expiry_month="06" ;;
      Jul) _expiry_month="07" ;; Aug) _expiry_month="08" ;; Sep) _expiry_month="09" ;;
      Oct) _expiry_month="10" ;; Nov) _expiry_month="11" ;; Dec) _expiry_month="12" ;;
    esac
    _cert_name="${_cdomain}_${_expiry_year}${_expiry_month}${_expiry_day}"
  fi

  _debug _cert_name "$_cert_name"

  # URL-encode certificate and key content
  _cert=$(_url_encode upper-hex <"$_cfullchain")
  _key=$(_url_encode upper-hex <"$_ckey")

  _debug2 _cert "$_cert"
  _debug2 _key "$_key"

  _set_yundun_upload_query "$_cert_name" "$_cert" "$_key"

  if _ali_rest "Upload certificate $_cert_name" "" POST; then
    _cert_id=$(echo "$response" | _egrep_o '"CertId":[0-9]*' | _egrep_o '[0-9]*$')
    _info "Certificate uploaded successfully. CertId: $_cert_id"
  else
    _err "Failed to upload certificate to Alibaba Cloud Certificate Management Service."
    return 1
  fi

  return 0
}

# name cert key
_set_yundun_upload_query() {
  endpoint=$Ali_YUNDUN_API
  query=''
  query=$query'AccessKeyId='$Ali_Key
  query=$query'&Action=UploadUserCertificate'
  query=$query'&Cert='$2
  query=$query'&Format=json'
  query=$query'&Key='$3
  query=$query'&Name='$1
  query=$query'&SignatureMethod=HMAC-SHA1'
  query=$query"&SignatureNonce=$(_ali_nonce)"
  query=$query'&SignatureVersion=1.0'
  query=$query'&Timestamp='$(_ali_timestamp)
  query=$query'&Version=2020-04-07'
}
