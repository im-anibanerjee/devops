V=${V:-kubernetes-validate}
for f in namespace-accounts-dev accounts-api-deployment pod-sidecar pod-init replicaset-demo deployment-recreate; do for v in 1.34 1.37; do echo "\$ kubernetes-validate --strict -k $v $f.yaml"; $V --strict -k $v $f.yaml 2>&1; done; done
echo "--- files that should fail, and files the schema cannot judge ---"
for f in bad-probe-typo bad-both-zero bad-selector-mismatch; do echo "\$ kubernetes-validate --strict -k 1.34 $f.yaml"; $V --strict -k 1.34 $f.yaml 2>&1 | cut -c1-260; echo "exit code: ${PIPESTATUS[0]}"; done
echo '$ kubernetes-validate -k 1.34 bad-probe-typo.yaml    (without --strict)'
$V -k 1.34 bad-probe-typo.yaml 2>&1 | cut -c1-200; echo "exit code: ${PIPESTATUS[0]}"
