# Hermes Family Gateway — Home Assistant OS add-on wrapper around Nous
# Research's published hermes-agent image.
#
# Same digest-pinned base as laris-co/hermes-gateway (see DOCS.md there for
# the full rationale): upstream publishes a real multi-arch image, so this
# add-on pulls it and layers on only an options.json -> env translation shim
# plus the family hardening block in run.sh.
FROM nousresearch/hermes-agent@sha256:143bdb9086bb2db645346179f11091e621ef6b7f4f9e5049ae7454bfeb3a0495

ENV HERMES_HOME=/data
ENV HERMES_WRITE_SAFE_ROOT=/data

COPY run.sh /addon/run.sh
RUN chmod 0755 /addon/run.sh

ENTRYPOINT [ "/addon/run.sh" ]
CMD [ "gateway", "run" ]
