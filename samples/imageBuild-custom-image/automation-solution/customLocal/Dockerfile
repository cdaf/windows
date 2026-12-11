# escape=`
ARG CONTAINER_IMAGE
FROM ${CONTAINER_IMAGE}

# Shared bootstrap between Docker and Vagrant
SHELL ["powershell", "-Command", "$ErrorActionPreference = 'Stop'; $ProgressPreference = 'Continue'; $verbosePreference='Continue';"]
ARG BUILD_EXAMPLE=default-should-not-be-used
ENV BUILD_EXAMPLE=${BUILD_EXAMPLE}
RUN if ( $env:BUILD_EXAMPLE -ne 'an-example-value' ) { Write-Host 'BUILD_EXAMPLE failed to load correctly!'; exit 1 }

RUN base.ps1 netfx-4.8-devpack

# If not using the CDAF base image
# RUN curl.exe -fsO "https://raw.githubusercontent.com/cdaf/windows/refs/heads/master/provisioning/base.ps1"
# RUN ./base.ps1 netfx-4.8-devpack

# Normal containers run a console application, this is just keeps the container from stopping 
CMD ["Wait-Event"]
