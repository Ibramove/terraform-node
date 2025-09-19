terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 2.29.0"
    }
  }
}

provider "kubernetes" {
  # Terraform réutilise ton kubeconfig (après oc login)
  config_path = "~/.kube/config"
}

# ---------- V1 / V2: code inline ----------
variable "node_code" {
  type        = string
  description = "Code Node.js inline. Change ce contenu pour passer de V1 à V2."
  default = <<-EOT
  const http = require('http');
  http.createServer((req,res)=>{
    if (req.url === '/') res.end('<h1>Node.js V2</h1>');
    else if (req.url === '/about') res.end('<p>About Node.js V2</p>');
    else { res.statusCode = 404; res.end('Not Found'); }
  }).listen(8080);
EOT

}

# ---------- ConfigMap avec server.js ----------
resource "kubernetes_config_map" "node_code" {
  metadata {
    name      = "node-code"
    namespace = "ibra93-dev"
    labels    = { app = "node-app" }
  }
  data = {
    "server.js" = var.node_code
  }
}

# ---------- Deployment ----------
resource "kubernetes_deployment" "node" {
  metadata {
    name      = "node-app"
    namespace = "ibra93-dev"
    labels    = { app = "node-app" }
  }

  spec {
    replicas = 1

    selector {
      match_labels = { app = "node-app" }
    }

    template {
      metadata {
        labels = { app = "node-app" }
        # Force un nouveau rollout à chaque changement de code
        annotations = { "config-checksum" = md5(var.node_code) }
      }

      spec {
        container {
          name  = "node"
          image = "registry.access.redhat.com/ubi9/nodejs-18:latest"

          command = ["node", "/app/server.js"]

          port { container_port = 8080 }

          # Monte un seul fichier server.js
          volume_mount {
            name       = "code"
            mount_path = "/app/server.js"
            sub_path   = "server.js"
          }
        }

        volume {
          name = "code"
          config_map {
            name = kubernetes_config_map.node_code.metadata[0].name
            items {
              key  = "server.js"
              path = "server.js"
            }
          }
        }
      }
    }
  }
}

# ---------- Service ----------
resource "kubernetes_service" "node" {
  metadata {
    name      = "node-service"
    namespace = "ibra93-dev"
    labels    = { app = "node-app" }
  }

  spec {
    selector = { app = "node-app" }

    port {
      port        = 8080
      target_port = 8080
      protocol    = "TCP"
    }

    type = "ClusterIP"
  }
}
