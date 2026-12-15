import { defineRailway, project, service } from "railway/iac";

export default defineRailway(() => {
  const weighhouseFeeder = service("weighhouse-feeder", {
    build: {
      buildEnvironment: "V3",
      builder: "DOCKERFILE",
      dockerfilePath: "Dockerfile",
    },
    deploy: {
      startCommand: "/entrypoint.sh",
      cronSchedule: "*/5 * * * *",
      restartPolicyType: "NEVER",
    },
    replicas: { "iad": 1 },
  });

  const weighhouseFeederMainnet = service("weighhouse-feeder-mainnet", {
    build: {
      buildEnvironment: "V3",
      builder: "DOCKERFILE",
      dockerfilePath: "Dockerfile",
    },
    deploy: {
      startCommand: "/entrypoint.sh",
      cronSchedule: "*/5 * * * *",
      restartPolicyType: "NEVER",
    },
    replicas: { "iad": 1 },
  });

  return project("weighhouse-feeder", {
    variables: { managed: false },
    resources: [weighhouseFeeder, weighhouseFeederMainnet],
  });
});
