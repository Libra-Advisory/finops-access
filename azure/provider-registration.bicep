targetScope = 'subscription'

@description('Management group identifier whose subscriptions will be processed.')
param managementGroupId string

@description('Full management group resource ID.')
param managementGroupResourceId string

@description('Azure Policy assignment to remediate after provider registration.')
param policyAssignmentId string

@description('Azure region used for the customer-owned Logic App.')
param location string

@description('Friendly customer or environment reference.')
param customerReference string

var resourceGroupName = 'libra-finops-onboarding-${uniqueString(subscription().id, managementGroupId)}'
var workflowName = 'libra-register-managedservices-${uniqueString(managementGroupId)}'

resource automationResourceGroup 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: resourceGroupName
  location: location
  tags: {
    ManagedBy: 'LibraFinOpsOnboarding'
    CustomerReference: customerReference
    Purpose: 'Register Microsoft.ManagedServices for Azure Lighthouse onboarding'
  }
}

resource providerRegistrationWorkflow 'Microsoft.Logic/workflows@2019-05-01' = {
  scope: automationResourceGroup
  name: workflowName
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    state: 'Enabled'
    definition: {
      '$schema': 'https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#'
      contentVersion: '1.0.0.0'
      triggers: {
        Every_hour: {
          type: 'Recurrence'
          recurrence: {
            frequency: 'Hour'
            interval: 1
          }
        }
      }
      actions: {
        List_management_group_descendants: {
          type: 'Http'
          inputs: {
            method: 'GET'
            uri: 'https://management.azure.com/providers/Microsoft.Management/managementGroups/${managementGroupId}/descendants?api-version=2020-05-01'
            authentication: {
              type: 'ManagedServiceIdentity'
              audience: 'https://management.azure.com/'
            }
          }
          runtimeConfiguration: {
            contentTransfer: {
              transferMode: 'Chunked'
            }
          }
        }
        For_each_descendant: {
          type: 'Foreach'
          foreach: '@body(''List_management_group_descendants'')?[''value'']'
          runAfter: {
            List_management_group_descendants: [
              'Succeeded'
            ]
          }
          actions: {
            If_subscription: {
              type: 'If'
              expression: {
                and: [
                  {
                    contains: [
                      '@toLower(item()?[''type''])'
                      'subscriptions'
                    ]
                  }
                ]
              }
              actions: {
                Register_Microsoft_ManagedServices: {
                  type: 'Http'
                  inputs: {
                    method: 'POST'
                    uri: '@concat(''https://management.azure.com'', item()?[''id''], ''/providers/Microsoft.ManagedServices/register?api-version=2021-04-01'')'
                    authentication: {
                      type: 'ManagedServiceIdentity'
                      audience: 'https://management.azure.com/'
                    }
                    headers: {
                      'Content-Type': 'application/json'
                    }
                  }
                }
              }
              else: {
                actions: {}
              }
            }
          }
        }
        Wait_for_provider_registration: {
          type: 'Wait'
          runAfter: {
            For_each_descendant: [
              'Succeeded'
            ]
          }
          inputs: {
            interval: {
              count: 2
              unit: 'Minute'
            }
          }
        }
        Start_Lighthouse_remediation: {
          type: 'Http'
          runAfter: {
            Wait_for_provider_registration: [
              'Succeeded'
            ]
          }
          inputs: {
            method: 'PUT'
            uri: 'https://management.azure.com${managementGroupResourceId}/providers/Microsoft.PolicyInsights/remediations/Libra-Azure-Lighthouse-Auto?api-version=2024-10-01'
            authentication: {
              type: 'ManagedServiceIdentity'
              audience: 'https://management.azure.com/'
            }
            headers: {
              'Content-Type': 'application/json'
            }
            body: {
              properties: {
                policyAssignmentId: policyAssignmentId
                parallelDeployments: 20
                resourceCount: 500
              }
            }
          }
        }
      }
      outputs: {}
    }
    parameters: {}
  }
  tags: {
    ManagedBy: 'LibraFinOpsOnboarding'
    CustomerReference: customerReference
  }
}

output principalId string = providerRegistrationWorkflow.identity.principalId
output workflowId string = providerRegistrationWorkflow.id
output resourceGroupName string = automationResourceGroup.name
