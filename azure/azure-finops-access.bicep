targetScope = 'managementGroup'

@description('Microsoft Entra tenant ID for the Libra managing tenant.')
param libraTenantId string

@description('Object ID of the Libra security group that receives delegated access.')
param libraPrincipalId string

@description('Friendly customer or environment reference.')
param customerReference string

@description('Subscription used to host the small customer-owned provider-registration Logic App.')
param automationSubscriptionId string

@description('Azure region used for deployment resources.')
param deploymentLocation string = 'uksouth'

@description('Display name shown for the Azure Lighthouse delegation.')
param managedByName string = 'Libra FinOps'

@description('Description shown for the Azure Lighthouse delegation.')
param managedByDescription string = 'Read-only delegated access for a Libra FinOps assessment.'

var templateVersion = '1.1.0'

// Azure built-in roles delegated to Libra.
var readerRoleDefinitionId = 'acdd72a7-3385-48ef-bd42-f606fba81ae7'
var costManagementReaderRoleDefinitionId = '72fafb9e-0641-4937-9268-a91bfd8191a3'
var carbonOptimizationReaderRoleDefinitionId = 'fa0d39e6-28e5-40cf-8521-1eb320653a4c'
var reservationsReaderRoleDefinitionId = '582fc458-8989-419f-a480-75249bc5db7e'

// Customer-owned policy remediation identity. Microsoft's management-group
// Lighthouse onboarding pattern requires sufficient rights to create the
// subscription-level Lighthouse registrations.
var ownerRoleDefinitionId = tenantResourceId(
  'Microsoft.Authorization/roleDefinitions'
  '8e3af657-a8ff-443c-a75c-2fe8c4bcb635'
)

var libraAuthorizations = [
  {
    principalId: libraPrincipalId
    principalIdDisplayName: 'Libra FinOps'
    roleDefinitionId: readerRoleDefinitionId
  }
  {
    principalId: libraPrincipalId
    principalIdDisplayName: 'Libra FinOps'
    roleDefinitionId: costManagementReaderRoleDefinitionId
  }
  {
    principalId: libraPrincipalId
    principalIdDisplayName: 'Libra FinOps'
    roleDefinitionId: carbonOptimizationReaderRoleDefinitionId
  }
  {
    principalId: libraPrincipalId
    principalIdDisplayName: 'Libra FinOps'
    roleDefinitionId: reservationsReaderRoleDefinitionId
  }
]

resource lighthousePolicyDefinition 'Microsoft.Authorization/policyDefinitions@2025-03-01' = {
  name: 'Libra-Enforce-Azure-Lighthouse'
  properties: {
    displayName: 'Enable Libra Azure Lighthouse on subscriptions'
    description: 'Delegates subscriptions in this management group to Libra for read-only FinOps assessment.'
    policyType: 'Custom'
    mode: 'All'
    metadata: {
      category: 'Libra FinOps'
      version: templateVersion
      customerReference: customerReference
    }
    parameters: {
      managedByTenantId: {
        type: 'String'
        defaultValue: libraTenantId
      }
      managedByName: {
        type: 'String'
        defaultValue: managedByName
      }
      managedByDescription: {
        type: 'String'
        defaultValue: managedByDescription
      }
      managedByAuthorizations: {
        type: 'Array'
        defaultValue: libraAuthorizations
      }
    }
    policyRule: {
      if: {
        field: 'type'
        equals: 'Microsoft.Resources/subscriptions'
      }
      then: {
        effect: 'deployIfNotExists'
        details: {
          type: 'Microsoft.ManagedServices/registrationDefinitions'
          deploymentScope: 'Subscription'
          existenceScope: 'Subscription'
          roleDefinitionIds: [
            ownerRoleDefinitionId
          ]
          existenceCondition: {
            allOf: [
              {
                field: 'type'
                equals: 'Microsoft.ManagedServices/registrationDefinitions'
              }
              {
                field: 'Microsoft.ManagedServices/registrationDefinitions/managedByTenantId'
                equals: '[parameters(''managedByTenantId'')]'
              }
            ]
          }
          deployment: {
            location: deploymentLocation
            properties: {
              mode: 'Incremental'
              parameters: {
                managedByTenantId: {
                  value: '[parameters(''managedByTenantId'')]'
                }
                managedByName: {
                  value: '[parameters(''managedByName'')]'
                }
                managedByDescription: {
                  value: '[parameters(''managedByDescription'')]'
                }
                managedByAuthorizations: {
                  value: '[parameters(''managedByAuthorizations'')]'
                }
              }
              template: {
                '$schema': 'https://schema.management.azure.com/schemas/2018-05-01/subscriptionDeploymentTemplate.json#'
                contentVersion: '1.0.0.0'
                parameters: {
                  managedByTenantId: {
                    type: 'string'
                  }
                  managedByName: {
                    type: 'string'
                  }
                  managedByDescription: {
                    type: 'string'
                  }
                  managedByAuthorizations: {
                    type: 'array'
                  }
                }
                variables: {
                  managedByRegistrationName: '[guid(parameters(''managedByName''))]'
                  managedByAssignmentName: '[guid(parameters(''managedByName''))]'
                }
                resources: [
                  {
                    type: 'Microsoft.ManagedServices/registrationDefinitions'
                    apiVersion: '2022-10-01'
                    name: '[variables(''managedByRegistrationName'')]'
                    properties: {
                      registrationDefinitionName: '[parameters(''managedByName'')]'
                      description: '[parameters(''managedByDescription'')]'
                      managedByTenantId: '[parameters(''managedByTenantId'')]'
                      authorizations: '[parameters(''managedByAuthorizations'')]'
                    }
                  }
                  {
                    type: 'Microsoft.ManagedServices/registrationAssignments'
                    apiVersion: '2022-10-01'
                    name: '[variables(''managedByAssignmentName'')]'
                    dependsOn: [
                      '[resourceId(''Microsoft.ManagedServices/registrationDefinitions'', variables(''managedByRegistrationName''))]'
                    ]
                    properties: {
                      registrationDefinitionId: '[resourceId(''Microsoft.ManagedServices/registrationDefinitions'', variables(''managedByRegistrationName''))]'
                    }
                  }
                ]
              }
            }
          }
        }
      }
    }
  }
}

resource lighthousePolicyAssignment 'Microsoft.Authorization/policyAssignments@2025-03-01' = {
  name: 'Libra-Azure-Lighthouse'
  location: deploymentLocation
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    displayName: 'Libra Azure Lighthouse onboarding'
    description: 'Ensures subscriptions in this management group are delegated to Libra for read-only FinOps assessment.'
    policyDefinitionId: lighthousePolicyDefinition.id
    enforcementMode: 'Default'
    parameters: {
      managedByTenantId: {
        value: libraTenantId
      }
      managedByName: {
        value: managedByName
      }
      managedByDescription: {
        value: managedByDescription
      }
      managedByAuthorizations: {
        value: libraAuthorizations
      }
    }
    metadata: {
      customerReference: customerReference
      managedBy: 'Libra'
      templateVersion: templateVersion
    }
  }
}

// The identity is owned by the customer and exists only to let Azure Policy
// create the subscription-level Lighthouse registration resources.
resource lighthouseRemediationOwner 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(managementGroup().id, lighthousePolicyAssignment.identity.principalId, ownerRoleDefinitionId)
  properties: {
    roleDefinitionId: ownerRoleDefinitionId
    principalId: lighthousePolicyAssignment.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

module providerRegistrar './modules/provider-registration.bicep' = {
  name: 'libra-provider-registration'
  scope: subscription(automationSubscriptionId)
  params: {
    managementGroupId: managementGroup().name
    managementGroupResourceId: managementGroup().id
    policyAssignmentId: lighthousePolicyAssignment.id
    location: deploymentLocation
    customerReference: customerReference
  }
}

var providerRegistrarRoleId = guid(managementGroup().id, 'Libra-ManagedServices-Registrar')

resource providerRegistrarRole 'Microsoft.Authorization/roleDefinitions@2022-04-01' = {
  name: providerRegistrarRoleId
  properties: {
    roleName: 'Libra ManagedServices Provider Registrar'
    description: 'Customer-owned automation permission to register Microsoft.ManagedServices and start Lighthouse remediation.'
    type: 'CustomRole'
    assignableScopes: [
      managementGroup().id
    ]
    permissions: [
      {
        actions: [
          'Microsoft.Management/managementGroups/read'
          'Microsoft.Management/managementGroups/descendants/read'
          'Microsoft.Resources/subscriptions/read'
          'Microsoft.Resources/subscriptions/providers/read'
          'Microsoft.Resources/subscriptions/providers/register/action'
          'Microsoft.PolicyInsights/remediations/read'
          'Microsoft.PolicyInsights/remediations/write'
          'Microsoft.Authorization/policyAssignments/read'
        ]
        notActions: []
        dataActions: []
        notDataActions: []
      }
    ]
  }
}

resource providerRegistrarRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(managementGroup().id, providerRegistrar.outputs.principalId, providerRegistrarRole.id)
  properties: {
    roleDefinitionId: providerRegistrarRole.id
    principalId: providerRegistrar.outputs.principalId
    principalType: 'ServicePrincipal'
  }
}

output customerReference string = customerReference
output managementGroupId string = managementGroup().name
output managementGroupResourceId string = managementGroup().id
output libraTenantId string = libraTenantId
output policyDefinitionId string = lighthousePolicyDefinition.id
output policyAssignmentId string = lighthousePolicyAssignment.id
output policyRemediationPrincipalId string = lighthousePolicyAssignment.identity.principalId
output providerRegistrarPrincipalId string = providerRegistrar.outputs.principalId
output providerRegistrarWorkflowId string = providerRegistrar.outputs.workflowId
output templateVersion string = templateVersion

output nextSteps string = '''
Libra Azure FinOps resource onboarding has been deployed.

The customer-owned automation will:
1. Discover subscriptions beneath management group ${managementGroup().name}.
2. Register Microsoft.ManagedServices on those subscriptions.
3. Start Azure Policy remediation to create the Libra Lighthouse delegations.
4. Repeat periodically so newly-added subscriptions are handled automatically.

Customer Reference: ${customerReference}
Management Group: ${managementGroup().name}
Policy Assignment: ${lighthousePolicyAssignment.id}

Billing-scope discovery and FOCUS export configuration are not included in this resource-access release.
'''
