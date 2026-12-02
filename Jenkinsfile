def notify(status){
	emailext (
		body: '$DEFAULT_CONTENT',
		recipientProviders: [
			[$class: 'CulpritsRecipientProvider'],
			[$class: 'DevelopersRecipientProvider'],
			[$class: 'RequesterRecipientProvider']
		],
		replyTo: '$DEFAULT_REPLYTO',
		subject: '$DEFAULT_SUBJECT',
		to: '$DEFAULT_RECIPIENTS'
	);
}

@NonCPS
def killall_jobs() {
	def jobname = env.JOB_NAME;
	def buildnum = env.BUILD_NUMBER.toInteger();
	def killnums = "";
	def job = Jenkins.instance.getItemByFullName(jobname);
	def fixed_job_name = env.JOB_NAME.replace('%2F','/');

	for (build in job.builds) {
		if (!build.isBuilding()) { continue; }
		if (buildnum == build.getNumber().toInteger()) { continue; println "equals" }
		if (buildnum < build.getNumber().toInteger()) { continue; println "newer" }

		echo "Kill task = ${build}";

		killnums += "#" + build.getNumber().toInteger() + ", ";

		build.doStop();
	}

	if (killnums != "") {
		//slackSend color: "danger", channel: "#jenkins", message: "Killing task(s) ${fixed_job_name} ${killnums} in favor of #${buildnum}, ignore following failed builds for ${killnums}";
	}

	echo "Done killing";
}

def buildStep(DOCKER_ROOT, DOCKERIMAGE, DOCKERTAG, EXTRATAG, DOCKERFILE, BUILD_NEXT, BUILD_OS, PREFIX, buildVersion) {
	def fixed_job_name = env.JOB_NAME.replace('%2F','/');

	try {
		sh "rm -rfv ./*"
		checkout scm;

		def buildenv = '';
		def tag = '';

		if (env.BRANCH_NAME.equals('master')) {
			buildenv = 'production';
			tag = "${DOCKERTAG}";
		} else if (env.BRANCH_NAME.equals('dev')) {
			buildenv = 'development';
			tag = "${DOCKERTAG}-dev";
		} else {
			throw new Exception("Invalid branch, stopping build!");
		}

		if (PREFIX.equals('')) {
			PREFIX = "${tag}";
		}

		if (!buildVersion.equals('')) {
			tag = "${tag}${buildVersion}";
		}

		def imageName = "${DOCKER_ROOT}/${DOCKERIMAGE}:${tag}_${EXTRATAG}";
		def customImage;

		docker.withRegistry("https://index.docker.io/v1/", "dockerhub") {
			stage("Building ${DOCKERIMAGE}:${tag} with Podman...") {
				sh """
					set -euo pipefail

					PODMAN_ROOT="\${PWD}/tmp/podman-${tag}_${EXTRATAG}"
					PODMAN_RUNROOT="\$(mktemp -d /tmp/podman-${tag}_${EXTRATAG}-run.XXXXXX)"

					cleanup_podman() {
						set +e

						#
						# First let Podman clean its own isolated storage.
						#
						podman \
							--root "\${PODMAN_ROOT}" \
							--runroot "\${PODMAN_RUNROOT}" \
							system reset \
							--force

						#
						# force_mask=700/rootless overlay can leave directories
						# owned by subordinate UIDs which the normal Jenkins
						# user cannot traverse.
						#
						# Enter the Podman user namespace to remove anything
						# left behind.
						#
						if [ -e "\${PODMAN_ROOT}" ]; then
							podman unshare \
								rm -rf "\${PODMAN_ROOT}"
						fi

						rm -rf "\${PODMAN_RUNROOT}"

						set -e
					}

					trap cleanup_podman EXIT

					mkdir -p "\${PODMAN_ROOT}"

					echo
					echo "=== Podman configuration ==="
					echo
					echo "Graph root: \${PODMAN_ROOT}"
					echo "Run root:   \${PODMAN_RUNROOT}"
					echo "Image:      ${imageName}"
					echo

					echo
					echo "=== Building image ==="
					echo

					podman \
						--root "\${PODMAN_ROOT}" \
						--runroot "\${PODMAN_RUNROOT}" \
						build \
						--build-arg BUILDENV=${buildenv} \
						--build-arg BUILD_OS=${BUILD_OS} \
						--build-arg BUILD_PFX=${tag} \
						--build-arg PREFIX=${PREFIX} \
						--network=host \
						--pull \
						--squash-all \
						-f ${DOCKERFILE} \
						-t ${imageName} \
						.

					podman \
						--root "\${PODMAN_ROOT}" \
						--runroot "\${PODMAN_RUNROOT}" \
						push \
						${imageName} \
						docker-daemon:${imageName}

					podman \
						--root "\${PODMAN_ROOT}" \
						--runroot "\${PODMAN_RUNROOT}" \
						image rm \
						-f \
						${imageName}

					#
					# cleanup_podman runs automatically here because of
					# the EXIT trap. It also runs if any command above fails.
					#
				"""

				// Create the Jenkins Docker Pipeline image object.
				customImage = docker.image(imageName);
			}

			stage("Pushing to docker hub registry...") {
				customImage.push();
			}
		}
	} catch(err) {
		currentBuild.result = 'FAILURE';

		notify(
			"Build Failed: ${fixed_job_name} #${env.BUILD_NUMBER} Target: ${DOCKER_ROOT}/${DOCKERIMAGE}:${DOCKERTAG}"
		);

		throw err;
	}
}

def buildManifest(DOCKER_ROOT, DOCKERIMAGE, DOCKERTAG, DOCKERFILE, PLATFORMS, BUILD_NEXT, buildVersion, isMainImage) {
	def fixed_job_name = env.JOB_NAME.replace('%2F','/');

	try {
		checkout scm;

		def buildenv = '';
		def tag = '';
		def tagWithoutBuildVersion = '';

		if (env.BRANCH_NAME.equals('master')) {
			buildenv = 'production';
			tag = "${DOCKERTAG}";
		} else if (env.BRANCH_NAME.equals('dev')) {
			buildenv = 'development';
			tag = "${DOCKERTAG}-dev";
		} else {
			throw new Exception("Invalid branch, stopping build!");
		}

		tagWithoutBuildVersion = tag;

		if (!buildVersion.equals('')) {
			tag = "${tag}${buildVersion}";
		}

		docker.withRegistry("https://index.docker.io/v1/", "dockerhub") {
			stage("Building ${DOCKERIMAGE}:${tag} manifest...") {
				sh('docker version');

				def platformsString = "";

				PLATFORMS.each { p ->
					sh("docker pull ${DOCKER_ROOT}/${DOCKERIMAGE}:${tag}_${p}");

					platformsString = "${platformsString} ${DOCKER_ROOT}/${DOCKERIMAGE}:${tag}_${p}";
				}

				sh(
					"docker manifest create ${DOCKER_ROOT}/${DOCKERIMAGE}:${tag} ${platformsString}"
				);

				sh(
					"docker manifest push --purge ${DOCKER_ROOT}/${DOCKERIMAGE}:${tag}"
				);

				// Without a BUILD_VERSION, the manifest above already has this tag.
				if (isMainImage && !buildVersion.equals('')) {
					sh(
						"docker manifest create ${DOCKER_ROOT}/${DOCKERIMAGE}:${tagWithoutBuildVersion} ${platformsString}"
					);

					sh(
						"docker manifest push --purge ${DOCKER_ROOT}/${DOCKERIMAGE}:${tagWithoutBuildVersion}"
					);
				}
			}
		}

		def branches = [:];

		BUILD_NEXT.each { v ->
			branches["Build ${v}"] = {
				build "${v}/${env.BRANCH_NAME}";
			}
		}

		parallel branches;
	} catch(err) {
		slackSend(
			color: "danger",
			channel: "#jenkins",
			message: "Build Failed: ${fixed_job_name} #${env.BUILD_NUMBER} Target: ${DOCKER_ROOT}/${DOCKERIMAGE}:${tag} (<${env.BUILD_URL}|Open>)"
		);

		currentBuild.result = 'FAILURE';

		notify(
			"Build Failed: ${fixed_job_name} #${env.BUILD_NUMBER} Target: ${DOCKER_ROOT}/${DOCKERIMAGE}:${tag}"
		);

		throw err;
	}
}

def steps(v, buildVersion, isMainImage) {
	def platforms = [:];

	v.Platforms.each { p ->
		platforms["Build ${v.DockerRoot}/${v.DockerImage}:${v.DockerTag}_${p}"] = {
			stage("Build ${p} version") {
				node(p) {
					buildStep(
						v.DockerRoot,
						v.DockerImage,
						v.DockerTag,
						p,
						v.Dockerfile,
						[],
						v.BuildParam,
						v.Prefix,
						buildVersion
					);
				}
			}
		}
	};

	parallel platforms;

	stage('Build multi-arch manifest') {
		node() {
			buildManifest(
				v.DockerRoot,
				v.DockerImage,
				v.DockerTag,
				v.Dockerfile,
				v.Platforms,
				v.BuildIfSuccessful,
				buildVersion,
				isMainImage
			);
		}
	}
}

properties([
	[
		$class: 'ParametersDefinitionProperty',
		parameterDefinitions: [
			[
				$class: 'StringParameterDefinition',
				name: 'BUILD_IMAGE',
				defaultValue: 'all'
			],
			[
				$class: 'StringParameterDefinition',
				name: 'BUILD_VERSION',
				defaultValue: ''
			],
			[
				$class: 'BooleanParameterDefinition',
				name: 'IS_MAIN_IMAGE',
				defaultValue: false
			]
		]
	]
]);

node('master') {
	// From params, with the defaults: a new branch or pull request job runs its first
	// build before properties() has defined the parameters.
	def buildImage = params.BUILD_IMAGE ?: 'all';
	def buildVersion = params.BUILD_VERSION ?: '';
	def isMainImage = params.IS_MAIN_IMAGE ?: false;

	if (buildImage.equals('all')) {
		killall_jobs();
	}

	def fixed_job_name = env.JOB_NAME.replace('%2F','/');

	checkout scm;

	def branches = [:];
	def project = readJSON file: "JenkinsEnv.json";

	// Only master and dev publish images: other branches and pull requests only
	// check that JenkinsEnv.json reads, and list what master would build from it.
	if (!env.BRANCH_NAME.equals('master') && !env.BRANCH_NAME.equals('dev')) {
		project.builds.each { v ->
			echo("${v.DockerRoot}/${v.DockerImage}:${v.DockerTag}");
		}
		return;
	}

	if (buildImage.equals('all')) {
		project.builds.each { v ->
			branches["Build ${v.DockerRoot}/${v.DockerImage}:${v.DockerTag}"] = {
				steps(v, buildVersion, isMainImage);
			}
		}
	} else {
		echo("Building: ${buildImage}");

		project.builds.each { v ->
			if ("${v.DockerTag}".equals("${buildImage}")) {
				branches["Build ${v.DockerRoot}/${v.DockerImage}:${v.DockerTag}"] = {
					steps(v, buildVersion, isMainImage);
				}
			}
		}
	}

	sh "rm -rf ./*";

	parallel branches;
}
