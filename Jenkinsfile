pipeline {
    agent any

    // The deploy target is kept in Jenkins, not in this public repo: Manage Jenkins → System →
    // Global properties → Environment variables (PROD_IP_KNEEP, PROD_PORT_KNEEP, PROD_USER_KNEEP,
    // DEPLOY_BRANCH_KNEEP).
    environment {
        DEPLOY_HOST   = "${env.PROD_IP_KNEEP}"
        DEPLOY_PORT   = "${env.PROD_PORT_KNEEP}"
        DEPLOY_USER   = "${env.PROD_USER_KNEEP}"
        DEPLOY_PATH   = "/home/bug/git/media/kneep"
        DEPLOY_BRANCH = "${env.DEPLOY_BRANCH_KNEEP}"
        // This pulls the secret text credential named 'discord_bug' into the env variable
        DISCORD_URL   = credentials('discord_bug')
    }

    stages {
        stage('Check for code changes') {
            // Таймаут неактивності на кожну стадію: збірка зупиняється, якщо 3 хв поспіль не пише
            // в лог. На рівні стадій, а не pipeline: таймаут pipeline рахує й чергу до єдиного
            // виконавця. 3 хв ≈ 1.5 × найдовша тиша нормальної збірки за останні 40 запусків.
            options { timeout(time: 3, unit: 'MINUTES', activity: true) }
            steps {
                script {
                    def changes = currentBuild.changeSets.collectMany { it.items.collectMany { item -> item.affectedFiles.collect { it.path } } }
                    def codePatterns = ['src/', 'public/', 'package.json', 'package-lock.json', 'vite.config.js', 'Dockerfile', 'nginx.default.conf', 'navidrome.toml', 'rebuild.sh']
                    def codeChanged = changes.isEmpty() || changes.any { path ->
                        codePatterns.any { pattern -> path.startsWith(pattern) }
                    }
                    if (!codeChanged) {
                        currentBuild.result = 'NOT_BUILT'
                        echo "No code/config changes — skipping deploy."
                        error('Skipping deploy — no code changes')
                    }
                }
            }
        }

        stage('Deploy to Server') {
            options { timeout(time: 3, unit: 'MINUTES', activity: true) }
            steps {
                script {
                    // Unset variables reach the shell as the string "null"; stop here with a clear message instead.
                    def missing = ['PROD_IP_KNEEP', 'PROD_PORT_KNEEP', 'PROD_USER_KNEEP', 'DEPLOY_BRANCH_KNEEP'].findAll { !env."${it}" }
                    if (missing) {
                        error("Jenkins global environment variables are not set: ${missing.join(', ')}")
                    }
                }
                // Ensure 'deploy-ssh' matches the ID of the SSH Key credential in Jenkins 
                // that gives access to the 'bug' user on 'nest.vps.pw'
                // The checkout is only fast-forwarded: it also holds server-side edits (the Navidrome
                // version in Dockerfile is bumped on the server), which a hard reset would throw away.
                // If the branch cannot be fast-forwarded, the deploy fails and nothing is changed.
                sshagent(['deploy-ssh']) {
                    sh """
                        # Connect to remote server
                        ssh -p ${DEPLOY_PORT} -o StrictHostKeyChecking=accept-new ${DEPLOY_USER}@${DEPLOY_HOST} "
                            # Stop script on first error
                            set -e
                            
                            echo 'Navigating to project directory...'
                            cd ${DEPLOY_PATH}

                            echo 'Fast-forwarding branch ${DEPLOY_BRANCH}...'
                            git fetch origin ${DEPLOY_BRANCH}
                            git checkout ${DEPLOY_BRANCH}
                            git merge --ff-only origin/${DEPLOY_BRANCH}

                            echo 'Running rebuild script...'
                            bash rebuild.sh

                            echo 'Deployment Finished Successfully!'
                        "
                    """
                }
            }
        }
    }

    post {
        success {
            discordSend description: ":white_check_mark: **Deploy to ${DEPLOY_HOST} (Kneep) was successful!**", 
                        footer: "Jenkins Build #${env.BUILD_NUMBER}", 
                        link: env.BUILD_URL, 
                        result: 'SUCCESS', 
                        title: "Kneep Deployment Success", 
                        webhookURL: env.DISCORD_URL
        }
        failure {
            discordSend description: ":no_entry: **Deploy to ${DEPLOY_HOST} (Kneep) FAILED!**\nCheck logs for details.", 
                        footer: "Jenkins Build #${env.BUILD_NUMBER}", 
                        link: env.BUILD_URL, 
                        result: 'FAILURE', 
                        title: "Kneep Deployment Error", 
                        webhookURL: env.DISCORD_URL
        }
    }
}
