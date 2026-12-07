Param (
	[string]$imageName,
	[string]$buildNumber,
	[string]$revision,
	[string]$action,
	[string]$rebuildImage,
	[string]$buildArgs
)

Import-Module Microsoft.PowerShell.Utility
Import-Module Microsoft.PowerShell.Management
Import-Module Microsoft.PowerShell.Security

$scriptName = 'containerBuild.ps1'
cmd /c "exit 0"

# Display value for masked variables, SHA-256 uppercase hexadecimal prefix and suffix
function maskValue ($value) {
	$hash = (Get-FileHash -InputStream $([IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($value))) -Algorithm SHA256).Hash
	"[$($hash.Substring(0,4))****$($hash.Substring(60,4))]"
}

# Common expression logging and error handling function, copied, not referenced to ensure atomic process
function executeExpression ($expression) {
	cmd /c "exit 0"
	$displayText = $expression
	foreach ( $maskedArg in $maskedArgs.Keys ) {
		$displayText = $displayText.Replace($maskedArg, $maskedArgs[$maskedArg])
	}
	Write-Host "[$(Get-Date)] $displayText"
	try {
		Invoke-Expression $expression
	    if(!$?) { Write-Host "[$scriptName] `$? = $?"; $error ; exit 1111 }
	} catch { Write-Output $_.Exception|format-list -force; $error ; exit 1112 }
    if ( $LASTEXITCODE ) {
    	if ( $LASTEXITCODE -ne 0 ) {
			Write-Host "[$scriptName] `$LASTEXITCODE = $LASTEXITCODE " -ForegroundColor Red ; $error ; exit $LASTEXITCODE
		} else {
			if ( $error ) {
				Write-Host "[$scriptName][WARN] $Error array populated by `$LASTEXITCODE = $LASTEXITCODE error follows...`n" -ForegroundColor Yellow
				$error
			}
		} 
	} else {
	    if ( $error ) {
			Write-Host "[$scriptName] `$error[0] = $error"; exit 1113
		}
	}
}

Write-Host "`n[$scriptName] ---------- start ----------"
if ( $imageName ) {
	Write-Host "[$scriptName]   imageName            : ${imageName} (passed, to be used in docker)"

	if ( $buildNumber ) { 
		Write-Host "[$scriptName]   buildNumber          : $buildNumber"
	} else {
		Write-Host "[$scriptName]   buildNumber          : (not supplied)"
	}

	if ( $revision ) { 
		Write-Host "[$scriptName]   revision             : $revision"
	} else {
		Write-Host "[$scriptName]   revision             : $revision (not supplied)"
	}

	if ( $action ) { 
		Write-Host "[$scriptName]   action               : $action"
	} else {
		Write-Host "[$scriptName]   action               : $action (not supplied)"
	}

	if ( $rebuildImage ) {
		Write-Host "[$scriptName]   rebuildImage         : $rebuildImage (choices are yes, no or imageonly)"
	} else {
		$rebuildImage = 'no'
		Write-Host "[$scriptName]   rebuildImage         : $rebuildImage (not supplied, so set to default)"
	}

	if ( $buildArgs ) {
		Write-Host "[$scriptName]   buildArgs            : $buildArgs"
	} else {
		Write-Host "[$scriptName]   buildArgs            : (not supplied)"
	}

	if ( $env:CDAF_DOCKER_RUN_ARGS ) {
		Write-Host "[$scriptName]   CDAF_DOCKER_RUN_ARGS : $env:CDAF_DOCKER_RUN_ARGS"
	}
	if ( $env:CDAF_DOCKER_BUILD_ARGS ) {
		Write-Host "[$scriptName]   CDAF_DOCKER_BUILD_ARGS : $env:CDAF_DOCKER_BUILD_ARGS"
	}

	$buildImage = "${imageName}_$($revision.ToLower())_containerbuild"
	Write-Host "[$scriptName]   buildImage           : $buildImage"
	Write-Host "[$scriptName]   DOCKER_HOST          : $env:DOCKER_HOST"
	Write-Host "[$scriptName]   pwd                  : $(Get-Location)"
	Write-Host "[$scriptName]   hostname             : $(hostname)"
	Write-Host "[$scriptName]   whoami               : $(whoami)"

} else {
	Write-Host "[$scriptName]   imageName            : (not supplied, only process CDAF automation load)"
}

if ( Test-Path ".\automation" ) {
	if ( (Get-Item $AUTOMATIONROOT).FullName -ne "$($(pwd).Path)\automation" ) {
		Write-Host "`n[$scriptName] Refreshing working copy of CDAF in root of workspace..."
		executeExpression "  Remove-Item -Recurse .\automation"
		executeExpression "  Copy-Item -Recurse -Force '$AUTOMATIONROOT' .\automation"
		$cleanupCDAF = 'yes'
	}
} else {
	if ( ((Get-Item $AUTOMATIONROOT).Parent).FullName -ne $(pwd).Path ) {
		Write-Host "`n[$scriptName] Create copy of CDAF in root of workspace..."
		executeExpression "  Copy-Item -Recurse -Force '$AUTOMATIONROOT' .\automation"
		$cleanupCDAF = 'yes'
	}
}

if ( $buildImage ) {
	
	$imageTag = 0
	foreach ( $imageDetails in docker images --filter label=cdaf.${buildImage}.image.version --format "{{.Tag}}" ) {
		try {
			$imageDetailsTag = [INT]$imageDetails
			if ( $imageTag -lt $imageDetailsTag ) { $imageTag = $imageDetailsTag }
		} catch {
			# Ignore tags that are not integers
			$Error.Clear()
		}
	}
	$newTag = $imageTag + 1

	if ( $imageTag ) {
		Write-Host "`n[$scriptName] Last image tag is $imageTag, new image will be ${newTag}"
	} else {
		$imageTag = 0
		Write-Host "`n[$scriptName] No existing images, new image will be ${newTag}"
	}
		
	if ( $rebuildImage -eq 'yes') {
		$otherOptions = " -rebuild $rebuildImage"
	}

	if ( $env:CDAF_DOCKER_BUILD_ARGS ) {
		if ( $buildArgs ) {
			$buildArgs += " $env:CDAF_DOCKER_BUILD_ARGS"
		} else {
			$buildArgs = $env:CDAF_DOCKER_BUILD_ARGS
		}
	}

	if ( $buildArgs ) {
		$otherOptions += " -optionalArgs '$buildArgs'"
	}

	executeExpression "& '$AUTOMATIONROOT\remote\dockerBuild.ps1' ${buildImage} ${newTag} $otherOptions"

	# Remove any older images	
	executeExpression "& '$AUTOMATIONROOT\remote\dockerClean.ps1' ${buildImage} ${newTag}"
	if ( $rebuildImage -ne 'imageonly') {
		# Retrieve the latest image number
		$imageTag = 0
		foreach ( $imageDetails in docker images --filter label=cdaf.${buildImage}.image.version --format "{{.Tag}}" ) {
			try {
				$imageDetailsTag = [INT]$imageDetails
				if ( $imageTag -lt $imageDetailsTag ) { $imageTag = $imageDetailsTag }
			} catch {
				# Ignore tags that are not integers
				$Error.Clear()
			}
		}
	
		Write-Host "[$scriptName] `$imageTag  : $imageTag"

		if ( $env:CDAF_DOCKER_RUN_ARGS ) {
			${buildCommand} += " $env:CDAF_DOCKER_RUN_ARGS"
		}

		if ( $CDAF_BUILD_ENV ) {
			${buildCommand} += " --env 'CDAF_BUILD_ENV=$CDAF_BUILD_ENV'"
		}

		foreach ( $envVar in Get-ChildItem env:) {
			if ($envVar.Name.Contains('CDAF_CB_')) {
				${buildCommand} += " --env '$(${envVar}.Name.Replace('CDAF_CB_', ''))=$(${envVar}.Value)'"
			}
		}

		${prefix} = (${SOLUTION}.ToUpper()).replace('-','_')
		foreach ( $envVar in Get-ChildItem env:) {
			if ($envVar.Name.Contains("CDAF_${prefix}_CB_")) {
				${buildCommand} += " --env '$(${envVar}.Name.Replace(`"CDAF_${prefix}_CB_`", ''))=$(${envVar}.Value)'"
			}
		}

		# 3.1.0.c Map masked environment variables without prefix, values are not logged
		# 3.1.0.d Include solution specific masked environment variables
		$maskedArgs = @{}
		foreach ( $envVar in Get-ChildItem env:) {
			foreach ( $maskPrefix in @('CDAF_CBM_', "CDAF_${prefix}_CBM_") ) {
				if ($envVar.Name.StartsWith($maskPrefix)) {
					$envName = $envVar.Name.Substring($maskPrefix.Length)
					${buildCommand} += " --env '${envName}=$(${envVar}.Value)'"
					$maskedArgs["--env '${envName}=$(${envVar}.Value)'"] = "--env '${envName}=$(maskValue $envVar.Value)'"
				}
			}
		}

		if ( $env:USERPROFILE ) {
			executeExpression "docker run -e 'CDAF_CONTAINER_BUILD=yes' --volume '${env:USERPROFILE}\:C:/solution/home' --volume '${WORKSPACE_ROOT}\:C:/solution/workspace' ${buildCommand} ${buildImage}:${imageTag} automation\ci.bat '$buildNumber' '$revision' '$action'"
		} else {
			executeExpression "docker run -e 'CDAF_CONTAINER_BUILD=yes' --volume '${WORKSPACE_ROOT}\:C:/solution/workspace' ${buildCommand} ${buildImage}:${imageTag} automation\ci.bat '$buildNumber' '$revision' '$action'"
		}

		Write-Host "`n[$scriptName] List and remove all stopped containers"
		executeExpression "docker ps --filter `"status=exited`" -a"
		$stopped = docker ps --filter "status=exited" -aq
		if ( $stopped ) { 
			executeExpression "docker rm $stopped"
		}
	}
	
	if ( $cleanupCDAF ) {
		executeExpression "Remove-Item -Recurse .\automation"
	}
}

Write-Host "`n[$scriptName] ---------- stop ----------"
$error.clear()
exit 0
