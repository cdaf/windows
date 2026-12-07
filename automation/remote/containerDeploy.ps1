Param (
	[string]$TARGET,
	[string]$RELEASE,
	[string]$SOLUTION,
	[string]$BUILDNUMBER,
	[string]$REVISION,
	[string]$imageDir
)


# Consolidated Error processing function
#  required : error message
#  optional : exit code, if not supplied only error message is written
function ERRMSG ($message, $exitcode) {
	if ( $exitcode ) {
		Write-Host "`n[$scriptName]$message" -ForegroundColor Red
	} else {
		Write-Warning "`n[$scriptName]$message"
	}
	if ( $error ) {
		$i = 0
		foreach ( $item in $Error )
		{
			Write-Host "`$Error[$i] $item"
			$i++
		}
		$Error.clear()
	}
	if ( $exitcode ) {
		if ( $env:CDAF_ERROR_DIAG ) {
			Write-Host "`n[$scriptName] Invoke custom diag `$env:CDAF_ERROR_DIAG = $env:CDAF_ERROR_DIAG`n"
			Invoke-Expression $env:CDAF_ERROR_DIAG
		}
		Write-Host "`n[$scriptName] Exit with LASTEXITCODE = $exitcode`n" -ForegroundColor Red
		exit $exitcode
	}
}

# Display value for masked variables, SHA-256 uppercase hexadecimal prefix and suffix
function maskValue ($value) {
	$hash = (Get-FileHash -InputStream $([IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($value))) -Algorithm SHA256).Hash
	"[$($hash.Substring(0,4))****$($hash.Substring(60,4))]"
}

# Common expression logging and error handling function, copied, not referenced to ensure atomic process
function executeExpression ($expression) {
	$displayText = $expression
	foreach ( $maskedArg in $maskedArgs.Keys ) {
		$displayText = $displayText.Replace($maskedArg, $maskedArgs[$maskedArg])
	}
	Write-Host "[$(Get-Date)] $displayText"
	try {
		Invoke-Expression $expression
	    if(!$?) { ERRMSG "[TRAP] `$? = $?" 1211 }
	} catch {
		$message = $_.Exception.Message
		$_.Exception | format-list -force
		$_.Exception.StackTrace
		if (( $LASTEXITCODE ) -and ( $LASTEXITCODE -ne 0 )) {
			ERRMSG "[DC][EXCEPTION] $message" $LASTEXITCODE
		} else {
			ERRMSG "[DC][EXCEPTION] $message" 1212
		}
	}
    if ( $LASTEXITCODE ) {
    	if ( $LASTEXITCODE -ne 0 ) {
			ERRMSG "[DC][EXIT] `$LASTEXITCODE is $LASTEXITCODE" $LASTEXITCODE
		} else {
			if ( $error ) {
				ERRMSG "[DC][WARN] `$LASTEXITCODE is $LASTEXITCODE, but standard error populated"
			}
		} 
	} else {
	    if ( $error ) {
	    	if ( $env:CDAF_IGNORE_WARNING -eq 'no' ) {
				ERRMSG "[DC][ERROR] `$env:CDAF_IGNORE_WARNING is 'no' so exiting" 1213
	    	} else {
				ERRMSG "[DC][WARN] `$LASTEXITCODE not set, but standard error populated"
	    	}
		}
	}
}

# Common expression logging and error handling function, copied, not referenced to ensure atomic process
function executeSuppress ($expression) {
	Write-Host "$expression"
	try {
		Invoke-Expression "$expression 2> `$null"
	    if(!$?) { Write-Host "[$scriptName] `$? = $?"; exit 1 }
	} catch { Write-Host $_.Exception|format-list -force; exit 2 }
	$error.clear()
    if (( $LASTEXITCODE ) -and ( $LASTEXITCODE -ne 0 )) { Write-Host "[$scriptName] Suppress `$LASTEXITCODE ($LASTEXITCODE)"; cmd /c "exit 0" } # reset LASTEXITCODE
}

$scriptName = 'containerDeploy.ps1'
$Error.clear()
cmd /c "exit 0"

Write-Host "`n[$scriptName] ---------- start ----------"
if ($TARGET) {
    Write-Host "[$scriptName] TARGET      : $TARGET"
} else {
    Write-Host "[$scriptName] TARGET not supplied, exit with `$LASTEXITCODE = 8021"; exit 8021
}

if ($RELEASE) {
    Write-Host "[$scriptName] RELEASE     : $RELEASE"
    $env:RELEASE = $RELEASE
} else {
    Write-Host "[$scriptName] RELEASE not supplied, exit with `$LASTEXITCODE = 8022"; exit 8022
}

if ($SOLUTION) {
	$SOLUTION = $SOLUTION.ToLower()
    Write-Host "[$scriptName] SOLUTION    : $SOLUTION"
} else {
    Write-Host "[$scriptName] SOLUTION not supplied, exit with `$LASTEXITCODE = 8023"; exit 8023
}

if ($BUILDNUMBER) {
    Write-Host "[$scriptName] BUILDNUMBER : $BUILDNUMBER"
} else {
    Write-Host "[$scriptName] BUILDNUMBER not supplied, exit with `$LASTEXITCODE = 8024"; exit 8024
}

if ($REVISION) {
    Write-Host "[$scriptName] REVISION    : $REVISION"
} else {
	$REVISION = 'container-deploy'
    Write-Host "[$scriptName] REVISION    : $REVISION (not supplied, default set)"
}

if ($imageDir) {
    Write-Host "[$scriptName] imageDir    : $imageDir"
} else {
	$imageDir = 'containerDeploy'
    Write-Host "[$scriptName] imageDir    : $imageDir (not supplied, default set)"
}

if ( $env:CDAF_DOCKER_BUILD_ARGS ) {
	Write-Host "[$scriptName] CDAF_DOCKER_BUILD_ARGS : $env:CDAF_DOCKER_BUILD_ARGS"
}

Write-Host "[$scriptName] pwd         : $CDAF_CORE`n"

# 2.7.1 runtimeFiles support
$manifest = "$CDAF_CORE\manifest.txt"
if ( ! ( Test-Path ${manifest} )) {
	$manifest = "${SOLUTIONROOT}\CDAF.solution"
	if ( ! ( Test-Path ${manifest} )) {
		Write-Host "[$scriptName] Properties not found in $CDAF_CORE\manifest.txt or ${manifest}!"
		exit 5343
	}
}

# 2.7.1 If runtime files declared, convert to a list
$runtimeFiles = & "$CDAF_CORE\getProperty.ps1" "${manifest}" "runtimeFiles"
if ( $runtimeFiles ) {
	$runtimeFiles = $runtimeFiles.Split()
}

# 2.6.1 Prepare the image build directory and Dockerfile
if ( Test-Path $imageDir ) {
	Write-Host "`n[$scriptName] $imageDir exists, perform custom image build...`n"

	# 2.7.1 Copy the declared list of files into build root
	foreach ( $fileName in $runtimeFiles ) {
		executeExpression "cp $fileName $imageDir"
	}
} else {
	Write-Host "`n[$scriptName] $imageDir does not exist, creating $(mkdir $imageDir), with default Dockerfile...`n"

	# 2.7.1 Copy the declared list of files into build root
	foreach ( $fileName in $runtimeFiles ) {
		executeExpression "cp $fileName $imageDir"
	}

	Set-Content "${imageDir}/Dockerfile" '# DOCKER-VERSION 1.2.0'
	Add-Content "${imageDir}/Dockerfile" 'ARG CONTAINER_IMAGE'
	Add-Content "${imageDir}/Dockerfile" 'FROM ${CONTAINER_IMAGE}'
	Add-Content "${imageDir}/Dockerfile" ''
	Add-Content "${imageDir}/Dockerfile" '# Copy solution, provision and then build'
	Add-Content "${imageDir}/Dockerfile" 'WORKDIR /solution'
	Add-Content "${imageDir}/Dockerfile" ''
	Add-Content "${imageDir}/Dockerfile" 'COPY properties/* /solution/deploy/'

	# 2.7.1 Copy the declared list of files into the image
	if ( $runtimeFiles ) {
		foreach ( $fileName in $runtimeFiles ) {
			Add-Content "${imageDir}/Dockerfile" "COPY $(Split-Path $fileName -leaf) /solution/deploy/"
		}
	}

	Add-Content "${imageDir}/Dockerfile" 'COPY deploy.zip .'
	Add-Content "${imageDir}/Dockerfile" 'RUN powershell -Command Expand-Archive deploy.zip'
	Add-Content "${imageDir}/Dockerfile" ''
	Add-Content "${imageDir}/Dockerfile" '# Unlike containerBuild the workspace is not volume mounted, this replicates what the remote deploy process does leaving the image ready to run'
	Add-Content "${imageDir}/Dockerfile" 'WORKDIR /solution/deploy'
	Add-Content "${imageDir}/Dockerfile" 'CMD ["./deploy.ps1", "${ENVIRONMENT}"]'

	Get-Content "${imageDir}/Dockerfile"
	Write-Host
}

if ( Test-Path automation ) {
	executeExpression "cp -Recurse automation $imageDir"
}

executeExpression "cp -Recurse propertiesForContainerTasks $imageDir/properties"

if ( Test-Path "..\${SOLUTION}-${BUILDNUMBER}.zip" ) {
	executeExpression "cp ..\${SOLUTION}-${BUILDNUMBER}.zip $imageDir/deploy.zip"
} else {
	Write-Host "`n[$scriptName][INFO] ..\${SOLUTION}-${BUILDNUMBER}.zip not found.`n"
}

executeExpression "cd $imageDir"

Write-Host "`n[$scriptName] Remove any remaining deploy containers from previous (failed) deployments"
$id = "${SOLUTION}_${REVISION}_containerdeploy".ToLower()
executeExpression "& '$CDAF_CORE\dockerRun.ps1' ${id}"
$env:CDAF_CD_ENVIRONMENT = $ENVIRONMENT
$dockerBuildOptions = ''
if ( $env:CDAF_DOCKER_BUILD_ARGS ) {
	$dockerBuildOptions = "-optionalArgs '$env:CDAF_DOCKER_BUILD_ARGS'"
}
executeExpression "& '$CDAF_CORE\dockerBuild.ps1' ${id} ${BUILDNUMBER} $dockerBuildOptions"

Write-Host "[$scriptName] Perform Remote Deployment activity using image ${id}:${BUILDNUMBER}"
foreach ( $envVar in Get-ChildItem env:) {
	if ($envVar.Name.Contains('CDAF_CD_')) {
		$buildCommand += " --env '$(${envVar}.Name.Replace('CDAF_CD_', ''))=$(${envVar}.Value)'"
	}
}

${prefix} = (${SOLUTION}.ToUpper()).replace('-','_')
foreach ( $envVar in Get-ChildItem env:) {
	if ($envVar.Name.Contains("CDAF_${prefix}_CD_")) {
		$buildCommand += " --env '$(${envVar}.Name.Replace(`"CDAF_${prefix}_CD_`", ''))=$(${envVar}.Value)'"
	}
}

# 3.1.0.c Map masked environment variables without prefix, values are not logged
# 3.1.0.d Include solution specific masked environment variables
$maskedArgs = @{}
foreach ( $envVar in Get-ChildItem env:) {
	foreach ( $maskPrefix in @('CDAF_CDM_', "CDAF_${prefix}_CDM_") ) {
		if ($envVar.Name.StartsWith($maskPrefix)) {
			$envName = $envVar.Name.Substring($maskPrefix.Length)
			$buildCommand += " --env '${envName}=$(${envVar}.Value)'"
			$maskedArgs["--env '${envName}=$(${envVar}.Value)'"] = "--env '${envName}=$(maskValue $envVar.Value)'"
		}
	}
}

# 2.8.2 Use the complete contents of run options environment variables without manipulation
foreach ( $envVar in Get-ChildItem env:) {
	if ($envVar.Name.Contains('CDAF_OPT_')) {
		$buildCommand += ' ' + $envVar.Value
	}
}

if ( $env:CDAF_DOCKER_RUN_ARGS ) {
	Write-Host "[$scriptName] CDAF_DOCKER_RUN_ARGS : $env:CDAF_DOCKER_RUN_ARGS"
	$buildCommand += " $env:CDAF_DOCKER_RUN_ARGS"
}

if (( ! $env:USERPROFILE ) -or ( $env:CDAF_HOME_MOUNT -eq 'no' )) {
	Write-Host "[$scriptName] `$CDAF_HOME_MOUNT = ${env:CDAF_HOME_MOUNT} (environment variable)"
	Write-Host "[$scriptName] `$USERPROFILE     = ${env:USERPROFILE} (environment variable)"
	executeExpression "docker run $buildCommand --label cdaf.${id}.container.instance=${REVISION} --name ${id} ${id}:${BUILDNUMBER} deploy.bat `"${TARGET}`" `"${RELEASE}`" `"${OPT_ARG}`""
} else {
	executeExpression "docker run --volume '${env:USERPROFILE}:C:/solution/home' $buildCommand --label 'cdaf.${id}.container.instance=${REVISION}' --name ${id} ${id}:${BUILDNUMBER} deploy.bat `"${TARGET}`" `"${RELEASE}`" `"${OPT_ARG}`""
}

Write-Host "`n[$scriptName] Shutdown containers based on '${id}'`n"
executeExpression "& '$CDAF_CORE\dockerRun.ps1' ${id}"

$runtimeRetain = & "$CDAF_CORE\getProperty.ps1" "${manifest}" "runtimeRetain"
if ( $runtimeRetain -eq 'yes' ) {
	Write-Host "[$scriptName] runtimeRetain = '${runtimeRetain}', no image clean performed for '${id}:${BUILDNUMBER}'"
} else {
	Write-Host "[$scriptName] Clean images based on '${id}:${BUILDNUMBER}'`n"
	executeExpression "& '$CDAF_CORE\dockerClean.ps1' ${id} ${BUILDNUMBER}"
}

Write-Host "`n[$scriptName] --- end ---`n"
