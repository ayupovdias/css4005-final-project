#!/bin/bash
. "$(dirname "$0")/lib.sh"
url=$(app_url)
bucket=$(tf_out bucket_name)
file=$(mktemp)
printf 'Thesis proposal draft, %s\n' "$(now)" >"$file"
say "create a thesis topic and upload an attachment"
id=$(curl -sk -X POST "$url/api/items" -H 'content-type: application/json' \
  -d '{"title":"Serverless cost models for student projects","description":"proposal with an attachment"}' | jq -r .id)
curl -sk -F "file=@$file;filename=proposal.txt;type=text/plain" "$url/api/items/$id/attachment" | jq .
say "the object is stored in the bucket under attachments/"
aws s3api list-objects-v2 --bucket "$bucket" --prefix "attachments/items/$id/" --query 'Contents[].[Key,Size,StorageClass]' --output table
say "get a short-lived presigned URL"
reply=$(curl -sk "$url/api/items/$id/attachment/url")
echo "$reply" | jq '.url |= (split("?")[0] + "?<signature hidden>")'
link=$(echo "$reply" | jq -r .url)
expires=$(echo "$reply" | jq -r .expires_in)
curl -s -o /dev/null -w "download right now: HTTP %{http_code}\n" "$link"
say "wait $((expires + 5)) s until the URL expires"
sleep $((expires + 5))
curl -s -w "\ndownload after expiry: HTTP %{http_code}\n" "$link" | tail -n 3
say "direct, unsigned access to the object is denied (Block Public Access)"
key=$(aws s3api list-objects-v2 --bucket "$bucket" --prefix "attachments/items/$id/" --query 'Contents[0].Key' --output text)
curl -s -o /dev/null -w "unsigned GET: HTTP %{http_code}\n" "https://$bucket.s3.$REGION.amazonaws.com/$key"
rm -f "$file"
