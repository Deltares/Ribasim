package Ribasim.buildTypes

import Templates.LinuxAgent
import jetbrains.buildServer.configs.kotlin.*
import jetbrains.buildServer.configs.kotlin.buildSteps.script

object Ribasim_MakeQgisPlugin : BuildType({
    templates(LinuxAgent)
    name = "Make QGIS plugin"

    artifactRules = "ribasim_qgis.zip"

    vcs {
        root(Ribasim.vcsRoots.Ribasim)
        cleanCheckout = true
    }

    steps {
        script {
            id = "RUNNER_2193"
            scriptContent = """
                #!/bin/bash
                source /usr/share/Modules/init/bash

                module load pixi
                pixi run install-ribasim-qgis

                # plugins.qgis.org offers experimental versions only to users who opt in,
                # and would otherwise rank a stable 2026.2.0-rc1 above 2026.2.0
                if grep --quiet '^version=.*-rc[0-9]' ribasim_qgis/metadata.txt; then
                    sed --in-place 's/^experimental=.*/experimental=True/' ribasim_qgis/metadata.txt
                fi
                grep '^version=\|^experimental=' ribasim_qgis/metadata.txt

                rm --recursive ribasim_qgis/scripts
                rm --recursive ribasim_qgis/tests
                rm ribasim_qgis/.coveragerc
                rsync --verbose --recursive --delete ribasim_qgis/ ribasim_qgis
                rm --force ribasim_qgis.zip
                zip -r ribasim_qgis.zip ribasim_qgis
            """.trimIndent()
        }
    }

    requirements {
        doesNotEqual("env.OS", "Windows_NT", "RQ_338")
    }

    disableSettings("RQ_338")
})
