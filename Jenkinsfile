pipeline {
    agent any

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
                    def codePatterns = ['src/', 'public/', 'package.json', 'package-lock.json', 'vite.config.js', 'Dockerfile', 'docker-compose.yml', 'nginx.default.conf', 'navidrome.toml', 'rebuild.sh']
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
                // Ensure 'deploy-ssh' matches the ID of the SSH Key credential in Jenkins 
                // that gives access to the 'bug' user on 'nest.vps.pw'
                sshagent(['deploy-ssh']) {
                    sh """
                        # Connect to remote server
                        ssh -p ${DEPLOY_PORT} -o StrictHostKeyChecking=accept-new ${DEPLOY_USER}@${DEPLOY_HOST} "
                            # Stop script on first error
                            set -e
                            
                            echo 'Navigating to project directory...'
                            cd ${DEPLOY_PATH}

                            echo 'Resetting local changes and pulling branch ${DEPLOY_BRANCH}...'
                            # Ensure we are on the correct branch and in a clean state
                            git fetch origin ${DEPLOY_BRANCH}
                            git checkout ${DEPLOY_BRANCH}
                            git reset --hard origin/${DEPLOY_BRANCH}
                            git clean -fd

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
