// Flow Canvas Hook - Professional drag-and-drop workflow canvas
// Features: Bezier curved edges, zoom/pan, smooth animations

const FlowCanvas = {
  mounted() {
    this.nodes = JSON.parse(this.el.dataset.nodes || '[]')
    this.edges = JSON.parse(this.el.dataset.edges || '[]')
    this.selectedNode = null
    this.selectedEdge = null
    this.dragging = null
    this.panning = null
    this.connecting = null
    this.pan = { x: 50, y: 50 }
    this.scale = 1
    this.minScale = 0.25
    this.maxScale = 2
    this.nodeWidth = 220
    this.nodeHeight = 80
    this.showMinimap = true
    this.minimapWidth = 180
    this.minimapHeight = 120
    this.minimapDragging = false
    this.selectedNodes = new Set()
    this.nodeStates = {} // Track execution states: { nodeId: 'running' | 'success' | 'error' }

    this.render()
    this.setupEventListeners()
    this.setupMinimapListeners()

    // Handle events from LiveView
    this.handleEvent("node_added", ({ node }) => {
      this.nodes.push(node)
      this.render()
    })

    this.handleEvent("node_deleted", ({ id }) => {
      this.nodes = this.nodes.filter(n => n.id !== id)
      this.edges = this.edges.filter(e => e.source !== id && e.target !== id)
      this.selectedNode = null
      this.render()
    })

    this.handleEvent("edge_deleted", ({ id }) => {
      this.edges = this.edges.filter(e => e.id !== id)
      this.selectedEdge = null
      this.render()
    })

    this.handleEvent("edge_added", ({ edge }) => {
      this.edges.push(edge)
      this.render()
    })

    this.handleEvent("execution_start", () => {
      this.nodeStates = {}
      this.nodes.forEach(n => this.nodeStates[n.id] = 'running')
      this.render()
    })

    this.handleEvent("execution_complete", ({ node_states }) => {
      node_states.forEach(({ id, state }) => {
        this.nodeStates[id] = state
      })
      this.render()
      setTimeout(() => {
        this.nodeStates = {}
        this.render()
      }, 5000)
    })

    this.handleEvent("execution_error", () => {
      Object.keys(this.nodeStates).forEach(id => {
        if (this.nodeStates[id] === 'running') {
          this.nodeStates[id] = 'error'
        }
      })
      this.render()
      setTimeout(() => {
        this.nodeStates = {}
        this.render()
      }, 5000)
    })
  },

  setupEventListeners() {
    const canvas = this.el

    // Prevent default drag behavior
    canvas.addEventListener('dragover', (e) => {
      e.preventDefault()
      e.dataTransfer.dropEffect = 'copy'
    })

    // Handle drop of new nodes
    canvas.addEventListener('drop', (e) => {
      e.preventDefault()
      const nodeType = e.dataTransfer.getData('application/node-type')
      if (nodeType) {
        const rect = canvas.getBoundingClientRect()
        const x = (e.clientX - rect.left - this.pan.x) / this.scale
        const y = (e.clientY - rect.top - this.pan.y) / this.scale
        this.pushEvent("add_node", { type: nodeType, position: { x, y } })
      }
    })

    // Mouse wheel / trackpad scroll for panning
    canvas.addEventListener('wheel', (e) => {
      e.preventDefault()
      this.pan.x -= e.deltaX
      this.pan.y -= e.deltaY
      this.render()
    }, { passive: false })

    // Mouse down - start drag, pan, or connection
    canvas.addEventListener('mousedown', (e) => {
      // Ignore if clicking on controls
      if (e.target.closest('.flow-controls')) return

      const rect = canvas.getBoundingClientRect()
      const screenX = e.clientX - rect.left
      const screenY = e.clientY - rect.top

      // Check for handle click (connection start)
      const handle = e.target.closest('.flow-node-handle')
      if (handle) {
        e.preventDefault()
        e.stopPropagation()
        const nodeEl = handle.closest('.flow-node')
        this.connecting = {
          sourceNodeId: nodeEl.dataset.id,
          sourceHandle: handle.dataset.handleId,
          sourceType: handle.dataset.handleType,
          startX: screenX,
          startY: screenY
        }
        return
      }

      // Check for delete button
      const deleteBtn = e.target.closest('.flow-node-delete')
      if (deleteBtn) {
        e.stopPropagation()
        this.pushEvent("delete_node", { id: deleteBtn.dataset.deleteNode })
        return
      }

      // Check for node click (drag or select)
      const nodeEl = e.target.closest('.flow-node')
      if (nodeEl) {
        e.preventDefault()
        const node = this.nodes.find(n => n.id === nodeEl.dataset.id)
        if (node) {
          this.dragging = {
            nodeId: node.id,
            startX: screenX,
            startY: screenY,
            originalX: node.position.x,
            originalY: node.position.y
          }
          
          if (e.shiftKey) {
            this.toggleNodeSelection(node.id)
          } else {
            this.selectNode(node.id)
          }
        }
        return
      }

      // Check for edge click
      const edgePath = e.target.closest('.flow-edge-clickable')
      if (edgePath) {
        this.selectNode(null)
        this.selectEdge(edgePath.dataset.id)
        return
      }

      // Canvas background - start panning and deselect
      if (e.button === 0) {
        e.preventDefault()
        this.panning = {
          startX: e.clientX,
          startY: e.clientY,
          startPanX: this.pan.x,
          startPanY: this.pan.y
        }
        this.selectNode(null)
        this.selectEdge(null)
      }
    })

    // Mouse move - drag, pan, or draw connection
    document.addEventListener('mousemove', (e) => {
      const rect = canvas.getBoundingClientRect()
      const screenX = e.clientX - rect.left
      const screenY = e.clientY - rect.top

      if (this.dragging) {
        const dx = (screenX - this.dragging.startX) / this.scale
        const dy = (screenY - this.dragging.startY) / this.scale
        const node = this.nodes.find(n => n.id === this.dragging.nodeId)
        if (node) {
          node.position.x = this.dragging.originalX + dx
          node.position.y = this.dragging.originalY + dy
          this.render()
        }
      }

      if (this.panning) {
        this.pan.x = this.panning.startPanX + (e.clientX - this.panning.startX)
        this.pan.y = this.panning.startPanY + (e.clientY - this.panning.startY)
        this.render()
      }

      if (this.connecting) {
        this.connecting.currentX = screenX
        this.connecting.currentY = screenY
        this.renderTempEdge()
      }
    })

    // Mouse up - end drag, pan, or connection
    document.addEventListener('mouseup', (e) => {
      if (this.dragging) {
        const node = this.nodes.find(n => n.id === this.dragging.nodeId)
        if (node) {
          this.pushEvent("nodes_change", {
            nodes: [{ id: node.id, position: node.position }]
          })
        }
        this.dragging = null
      }

      if (this.panning) {
        this.panning = null
      }

      if (this.connecting) {
        // Check if dropped on a handle
        const handle = document.elementFromPoint(e.clientX, e.clientY)?.closest('.flow-node-handle')
        if (handle && handle.dataset.handleType !== this.connecting.sourceType) {
          const targetNodeId = handle.closest('.flow-node').dataset.id
          if (this.connecting.sourceType === 'output') {
            this.pushEvent("connect", {
              source: this.connecting.sourceNodeId,
              target: targetNodeId,
              sourceHandle: this.connecting.sourceHandle,
              targetHandle: handle.dataset.handleId
            })
          } else {
            this.pushEvent("connect", {
              source: targetNodeId,
              target: this.connecting.sourceNodeId,
              sourceHandle: handle.dataset.handleId,
              targetHandle: this.connecting.sourceHandle
            })
          }
        }
        this.connecting = null
        this.removeTempEdge()
      }
    })

    // Keyboard shortcuts
    document.addEventListener('keydown', (e) => {
      if ((e.metaKey || e.ctrlKey) && e.key === 's') {
        e.preventDefault()
        this.pushEvent("save_workflow", {})
      }

      if (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA') return

      if (e.key === '?') {
        e.preventDefault()
        this.pushEvent("toggle_keyboard_help", {})
      }

      if (e.key === 'Escape') {
        this.pushEvent("close_config", {})
      }

      if (e.key === 'Delete' || e.key === 'Backspace') {
        if (this.selectedNodes.size > 0) {
          e.preventDefault()
          this.selectedNodes.forEach(id => {
            this.pushEvent("delete_node", { id })
          })
          this.selectedNodes.clear()
          this.selectedNode = null
        } else if (this.selectedEdge) {
          e.preventDefault()
          this.pushEvent("delete_edge", { id: this.selectedEdge })
        }
      }

      if ((e.metaKey || e.ctrlKey) && e.key === 'd') {
        e.preventDefault()
        if (this.selectedNode) {
          this.pushEvent("duplicate_node", { id: this.selectedNode })
        }
      }
    })
  },

  setupMinimapListeners() {
    document.addEventListener('mousedown', (e) => {
      const minimap = e.target.closest('.flow-minimap')
      if (!minimap) return
      
      e.preventDefault()
      e.stopPropagation()
      this.minimapDragging = true
      this.handleMinimapNav(e)
    })

    document.addEventListener('mousemove', (e) => {
      if (!this.minimapDragging) return
      this.handleMinimapNav(e)
    })

    document.addEventListener('mouseup', () => {
      this.minimapDragging = false
    })
  },

  handleMinimapNav(e) {
    const minimap = document.querySelector('.flow-minimap')
    if (!minimap) return
    
    const rect = minimap.getBoundingClientRect()
    const bounds = this.getNodeBounds()
    if (!bounds) return

    const padding = 20
    const scaleX = (this.minimapWidth - padding * 2) / bounds.width
    const scaleY = (this.minimapHeight - padding * 2) / bounds.height
    const minimapScale = Math.min(scaleX, scaleY, 0.12)

    const clickX = Math.max(0, Math.min(e.clientX - rect.left, this.minimapWidth))
    const clickY = Math.max(0, Math.min(e.clientY - rect.top, this.minimapHeight))

    const worldX = bounds.minX + (clickX - padding) / minimapScale
    const worldY = bounds.minY + (clickY - padding) / minimapScale

    const canvasRect = this.el.getBoundingClientRect()
    this.pan.x = canvasRect.width / 2 - worldX * this.scale
    this.pan.y = canvasRect.height / 2 - worldY * this.scale
    this.render()
  },

  selectNode(id) {
    this.selectedNode = id
    this.selectedNodes.clear()
    if (id) {
      this.selectedNodes.add(id)
    }
    this.selectedEdge = null
    if (id) {
      this.pushEvent("select_node", { id })
    } else {
      this.pushEvent("select_node", { id: null })
    }
    this.render()
  },

  toggleNodeSelection(id) {
    if (this.selectedNodes.has(id)) {
      this.selectedNodes.delete(id)
    } else {
      this.selectedNodes.add(id)
    }
    this.selectedNode = this.selectedNodes.size === 1 ? [...this.selectedNodes][0] : null
    this.selectedEdge = null
    
    if (this.selectedNodes.size === 1) {
      this.pushEvent("select_node", { id: [...this.selectedNodes][0] })
    } else {
      this.pushEvent("select_node", { id: null })
    }
    this.render()
  },

  selectEdge(id) {
    this.selectedEdge = id
    this.selectedNode = null
    this.selectedNodes.clear()
    this.pushEvent("select_node", { id: null })
    this.render()
  },

  // Convert viewport coords to screen coords
  toScreen(x, y) {
    return {
      x: x * this.scale + this.pan.x,
      y: y * this.scale + this.pan.y
    }
  },

  // Get bezier path for an edge
  getEdgePath(sourceNode, targetNode) {
    const x1 = sourceNode.position.x + this.nodeWidth
    const y1 = sourceNode.position.y + this.nodeHeight / 2
    const x2 = targetNode.position.x
    const y2 = targetNode.position.y + this.nodeHeight / 2

    const dx = Math.abs(x2 - x1)
    const cp = Math.min(dx * 0.5, 100)

    return `M ${x1} ${y1} C ${x1 + cp} ${y1}, ${x2 - cp} ${y2}, ${x2} ${y2}`
  },

  renderTempEdge() {
    let tempEdge = this.el.querySelector('.temp-edge')
    if (!tempEdge) {
      const svg = this.el.querySelector('.flow-edges-overlay')
      if (!svg) return
      tempEdge = document.createElementNS('http://www.w3.org/2000/svg', 'path')
      tempEdge.classList.add('temp-edge')
      tempEdge.setAttribute('fill', 'none')
      tempEdge.setAttribute('stroke', '#3b82f6')
      tempEdge.setAttribute('stroke-width', '2')
      tempEdge.setAttribute('stroke-dasharray', '6,4')
      svg.appendChild(tempEdge)
    }

    const { startX, startY, currentX, currentY } = this.connecting
    const dx = Math.abs(currentX - startX)
    const cp = Math.min(dx * 0.5, 80)
    const path = `M ${startX} ${startY} C ${startX + cp} ${startY}, ${currentX - cp} ${currentY}, ${currentX} ${currentY}`
    tempEdge.setAttribute('d', path)
  },

  removeTempEdge() {
    const tempEdge = this.el.querySelector('.temp-edge')
    if (tempEdge) tempEdge.remove()
  },

  zoomIn() {
    const rect = this.el.getBoundingClientRect()
    const centerX = rect.width / 2
    const centerY = rect.height / 2
    const newScale = Math.min(this.maxScale, this.scale * 1.25)
    const scaleChange = newScale / this.scale
    this.pan.x = centerX - (centerX - this.pan.x) * scaleChange
    this.pan.y = centerY - (centerY - this.pan.y) * scaleChange
    this.scale = newScale
    this.render()
  },

  zoomOut() {
    const rect = this.el.getBoundingClientRect()
    const centerX = rect.width / 2
    const centerY = rect.height / 2
    const newScale = Math.max(this.minScale, this.scale / 1.25)
    const scaleChange = newScale / this.scale
    this.pan.x = centerX - (centerX - this.pan.x) * scaleChange
    this.pan.y = centerY - (centerY - this.pan.y) * scaleChange
    this.scale = newScale
    this.render()
  },

  resetView() {
    this.scale = 1
    this.pan = { x: 50, y: 50 }
    this.render()
  },

  fitToView() {
    if (this.nodes.length === 0) return
    const rect = this.el.getBoundingClientRect()
    const padding = 100

    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity
    this.nodes.forEach(n => {
      minX = Math.min(minX, n.position.x)
      minY = Math.min(minY, n.position.y)
      maxX = Math.max(maxX, n.position.x + this.nodeWidth)
      maxY = Math.max(maxY, n.position.y + this.nodeHeight)
    })

    const contentW = maxX - minX
    const contentH = maxY - minY
    const scaleX = (rect.width - padding) / contentW
    const scaleY = (rect.height - padding) / contentH
    this.scale = Math.min(Math.max(Math.min(scaleX, scaleY), this.minScale), this.maxScale)

    this.pan.x = (rect.width - contentW * this.scale) / 2 - minX * this.scale
    this.pan.y = (rect.height - contentH * this.scale) / 2 - minY * this.scale
    this.render()
  },

  toggleMinimap() {
    this.showMinimap = !this.showMinimap
    this.render()
  },

  getNodeBounds() {
    if (this.nodes.length === 0) return null
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity
    this.nodes.forEach(n => {
      minX = Math.min(minX, n.position.x)
      minY = Math.min(minY, n.position.y)
      maxX = Math.max(maxX, n.position.x + this.nodeWidth)
      maxY = Math.max(maxY, n.position.y + this.nodeHeight)
    })
    return { minX, minY, maxX, maxY, width: maxX - minX, height: maxY - minY }
  },

  renderMinimap() {
    const bounds = this.getNodeBounds()
    if (!bounds || !this.showMinimap) return ''

    const padding = 20
    const scaleX = (this.minimapWidth - padding * 2) / bounds.width
    const scaleY = (this.minimapHeight - padding * 2) / bounds.height
    const minimapScale = Math.min(scaleX, scaleY, 0.12)

    const canvasRect = this.el.getBoundingClientRect()
    const viewportW = canvasRect.width / this.scale
    const viewportH = canvasRect.height / this.scale
    const viewportX = -this.pan.x / this.scale
    const viewportY = -this.pan.y / this.scale

    const nodesHtml = this.nodes.map(node => {
      const x = padding + (node.position.x - bounds.minX) * minimapScale
      const y = padding + (node.position.y - bounds.minY) * minimapScale
      const w = this.nodeWidth * minimapScale
      const h = this.nodeHeight * minimapScale
      const styles = this.getCategoryStyles(node.data?.category_color)
      return `<div style="position:absolute;left:${x}px;top:${y}px;width:${w}px;height:${h}px;background:${styles.border};border-radius:2px;opacity:0.8;pointer-events:none"></div>`
    }).join('')

    const vpX = padding + (viewportX - bounds.minX) * minimapScale
    const vpY = padding + (viewportY - bounds.minY) * minimapScale
    const vpW = viewportW * minimapScale
    const vpH = viewportH * minimapScale

    return `
      <div class="flow-minimap absolute bottom-12 right-12 z-40" 
           style="width:${this.minimapWidth}px;height:${this.minimapHeight}px;background:rgba(15,23,42,0.95);border:1px solid #334155;border-radius:8px;overflow:hidden;box-shadow:0 4px 16px rgba(0,0,0,0.4);cursor:crosshair"
           ondragover="event.preventDefault();event.stopPropagation()"
           ondrop="event.preventDefault();event.stopPropagation()">
        <div style="position:absolute;top:4px;left:8px;font-size:9px;color:#64748b;text-transform:uppercase;letter-spacing:0.5px;pointer-events:none">Overview</div>
        ${nodesHtml}
        <div class="minimap-viewport" style="position:absolute;left:${vpX}px;top:${vpY}px;width:${Math.max(vpW, 10)}px;height:${Math.max(vpH, 10)}px;border:2px solid #60a5fa;border-radius:3px;background:rgba(96,165,250,0.15);pointer-events:none;transition:left 0.05s,top 0.05s"></div>
      </div>
    `
  },

  getCategoryStyles(color) {
    const styles = {
      orange: { border: '#f97316', bg: '#fff7ed', text: '#c2410c' },
      purple: { border: '#a855f7', bg: '#faf5ff', text: '#7e22ce' },
      slate: { border: '#64748b', bg: '#f8fafc', text: '#475569' },
      cyan: { border: '#06b6d4', bg: '#ecfeff', text: '#0e7490' },
      blue: { border: '#3b82f6', bg: '#eff6ff', text: '#1d4ed8' },
      gray: { border: '#6b7280', bg: '#f9fafb', text: '#374151' }
    }
    return styles[color] || styles.gray
  },

  getValidationState(node) {
    const isTrigger = node.type?.startsWith('trigger_')
    const hasInputs = node.data?.inputs?.length > 0
    const hasOutputs = node.data?.outputs?.length > 0
    
    const hasIncomingEdge = this.edges.some(e => e.target === node.id)
    const hasOutgoingEdge = this.edges.some(e => e.source === node.id)
    
    if (!isTrigger && hasInputs && !hasIncomingEdge) {
      return 'disconnected'
    }
    if (hasOutputs && !hasOutgoingEdge && !isTrigger) {
      return 'warning'
    }
    return 'valid'
  },

  getExecutionStateStyles(nodeId) {
    const state = this.nodeStates[nodeId]
    if (!state) return { border: null, glow: null, animation: '' }
    
    switch (state) {
      case 'running':
        return {
          border: '#3b82f6',
          glow: '0 0 0 3px rgba(59, 130, 246, 0.4), 0 0 20px rgba(59, 130, 246, 0.3)',
          animation: 'animation: flow-pulse 1.5s ease-in-out infinite;'
        }
      case 'success':
        return {
          border: '#10b981',
          glow: '0 0 0 3px rgba(16, 185, 129, 0.4), 0 0 20px rgba(16, 185, 129, 0.3)',
          animation: ''
        }
      case 'error':
        return {
          border: '#ef4444',
          glow: '0 0 0 3px rgba(239, 68, 68, 0.4), 0 0 20px rgba(239, 68, 68, 0.3)',
          animation: ''
        }
      default:
        return { border: null, glow: null, animation: '' }
    }
  },

  render() {
    // Build edges SVG paths in viewport coordinates
    const edgePaths = this.edges.map(edge => {
      const sourceNode = this.nodes.find(n => n.id === edge.source)
      const targetNode = this.nodes.find(n => n.id === edge.target)
      if (!sourceNode || !targetNode) return null

      const path = this.getEdgePath(sourceNode, targetNode)
      const selected = this.selectedEdge === edge.id

      return { id: edge.id, path, selected }
    }).filter(Boolean)

    // Build nodes HTML
    const nodesHtml = this.nodes.map(node => {
      const styles = this.getCategoryStyles(node.data?.category_color)
      const execStyles = this.getExecutionStateStyles(node.id)
      const validationState = this.getValidationState(node)
      const isSelected = this.selectedNodes.has(node.id)
      const isPrimary = this.selectedNode === node.id
      const isTrigger = node.type?.startsWith('trigger_')
      const { x, y } = node.position
      
      const borderColor = execStyles.border || styles.border
      const boxShadow = execStyles.glow || '0 4px 12px rgba(0,0,0,0.1)'
      const defaultShadow = execStyles.glow || '0 4px 12px rgba(0,0,0,0.1)'
      const hoverShadow = execStyles.glow || '0 8px 20px rgba(0,0,0,0.15)'
      
      const borderStyle = validationState === 'disconnected' ? 'dashed' : 'solid'
      const validationBorderColor = validationState === 'disconnected' ? '#ef4444' : borderColor

      return `
        <div
          class="flow-node absolute rounded-xl cursor-grab select-none ${isSelected ? (isPrimary ? 'ring-2 ring-blue-500 ring-offset-2' : 'ring-2 ring-blue-400/50 ring-offset-1') : ''}"
          style="
            left: ${x}px; top: ${y}px;
            width: ${this.nodeWidth}px;
            border: 2px ${borderStyle} ${validationBorderColor};
            background: ${styles.bg};
            box-shadow: ${boxShadow};
            transition: transform 0.15s ease, box-shadow 0.15s ease;
            ${execStyles.animation}
            overflow: hidden;
          "
          onmouseenter="this.style.transform='scale(1.02)';this.style.boxShadow='${hoverShadow}'"
          onmouseleave="this.style.transform='scale(1)';this.style.boxShadow='${defaultShadow}'"
          data-id="${node.id}"
        >
          ${isTrigger ? `
            <div class="absolute left-0 top-0 bottom-0 w-1.5" style="background: ${styles.border}"></div>
          ` : ''}
          ${validationState === 'disconnected' ? `
            <div class="absolute -top-2 -right-2 w-5 h-5 bg-red-500 text-white rounded-full flex items-center justify-center shadow z-10" title="Node is not connected">
              <svg class="w-3 h-3" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 9v2m0 4h.01m-6.938 4h13.856c1.54 0 2.502-1.667 1.732-3L13.732 4c-.77-1.333-2.694-1.333-3.464 0L3.34 16c-.77 1.333.192 3 1.732 3z"/></svg>
            </div>
          ` : ''}
          ${validationState === 'warning' ? `
            <div class="absolute -top-2 -right-2 w-5 h-5 bg-amber-500 text-white rounded-full flex items-center justify-center shadow z-10" title="Node has no outgoing connections">
              <svg class="w-3 h-3" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 9v2m0 4h.01"/></svg>
            </div>
          ` : ''}
          ${isSelected && validationState === 'valid' ? `
            <button class="flow-node-delete absolute -top-2 -right-2 w-5 h-5 bg-red-500 text-white rounded-full flex items-center justify-center hover:bg-red-600 shadow z-10" data-delete-node="${node.id}">
              <svg class="w-3 h-3" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12"/></svg>
            </button>
          ` : ''}
          <div class="px-3 py-2 border-b ${isTrigger ? 'pl-4' : ''}" style="border-color: ${styles.border}30">
            <div class="font-semibold text-sm truncate" style="color: ${styles.text}">${node.data?.label || node.type}</div>
          </div>
          ${node.data?.description ? `<div class="px-3 py-2 text-xs text-gray-500 line-clamp-2 ${isTrigger ? 'pl-4' : ''}">${node.data.description}</div>` : ''}
          ${(node.data?.inputs?.length > 0) ? `
            <div class="absolute left-0 top-1/2 -translate-x-1/2 -translate-y-1/2 flex flex-col gap-2">
              ${node.data.inputs.map(inp => `
                <div class="flow-node-handle group relative w-3 h-3 rounded-full cursor-crosshair" style="background:${styles.border};border:2px solid white;box-shadow:0 1px 3px rgba(0,0,0,0.2)" data-handle-type="input" data-handle-id="${inp}">
                  <div class="handle-tooltip opacity-0 group-hover:opacity-100 absolute right-full mr-2 top-1/2 -translate-y-1/2 bg-gray-900 text-white text-xs px-2 py-1 rounded whitespace-nowrap pointer-events-none transition-opacity z-50">${inp}</div>
                </div>
              `).join('')}
            </div>
          ` : ''}
          ${(node.data?.outputs?.length > 0) ? `
            <div class="absolute right-0 top-1/2 translate-x-1/2 -translate-y-1/2 flex flex-col gap-2">
              ${node.data.outputs.map(out => `
                <div class="flow-node-handle group relative w-3 h-3 rounded-full cursor-crosshair" style="background:${styles.border};border:2px solid white;box-shadow:0 1px 3px rgba(0,0,0,0.2)" data-handle-type="output" data-handle-id="${out}">
                  <div class="handle-tooltip opacity-0 group-hover:opacity-100 absolute left-full ml-2 top-1/2 -translate-y-1/2 bg-gray-900 text-white text-xs px-2 py-1 rounded whitespace-nowrap pointer-events-none transition-opacity z-50">${out}</div>
                </div>
              `).join('')}
            </div>
          ` : ''}
        </div>
      `
    }).join('')

    // Edges in viewport coords
    const edgesSvg = edgePaths.map(e => `
      <g class="flow-edge-group" data-id="${e.id}">
        <path class="flow-edge-clickable cursor-pointer" d="${e.path}" fill="none" stroke="transparent" stroke-width="15" data-id="${e.id}"/>
        <path d="${e.path}" fill="none" stroke="${e.selected ? '#3b82f6' : '#94a3b8'}" stroke-width="${e.selected ? 2.5 : 2}"/>
        <path d="${e.path}" fill="none" stroke="${e.selected ? '#3b82f6' : '#94a3b8'}" stroke-width="${e.selected ? 2.5 : 2}" marker-end="url(#arrow${e.selected ? '-sel' : ''})"/>
      </g>
    `).join('')

    this.el.innerHTML = `
      <div class="flow-canvas-bg absolute inset-0 cursor-grab" style="background:#1e293b;background-image:radial-gradient(#334155 1px,transparent 1px);background-size:20px 20px">
        <!-- Viewport -->
        <div class="flow-viewport absolute" style="transform-origin:0 0;transform:translate(${this.pan.x}px,${this.pan.y}px) scale(${this.scale})">
          <svg class="absolute" style="width:10000px;height:10000px;overflow:visible">
            <defs>
              <marker id="arrow" markerWidth="8" markerHeight="6" refX="7" refY="3" orient="auto"><polygon points="0 0,8 3,0 6" fill="#94a3b8"/></marker>
              <marker id="arrow-sel" markerWidth="8" markerHeight="6" refX="7" refY="3" orient="auto"><polygon points="0 0,8 3,0 6" fill="#3b82f6"/></marker>
            </defs>
            ${edgesSvg}
          </svg>
          ${nodesHtml}
        </div>

        <!-- Overlay SVG for temp edges (screen coords) -->
        <svg class="flow-edges-overlay absolute inset-0 w-full h-full pointer-events-none" style="overflow:visible"></svg>

        <!-- Zoom Controls - positioned above minimap -->
        <div class="flow-controls absolute bottom-${this.showMinimap ? '36' : '12'} right-12 flex items-center gap-1 bg-gray-800/90 rounded-lg p-1 shadow-lg border border-gray-700 z-50" style="bottom: ${this.showMinimap ? '148px' : '48px'}">
          <button onclick="window.flowCanvas.zoomOut()" class="w-7 h-7 flex items-center justify-center text-gray-300 hover:text-white hover:bg-gray-700 rounded" title="Zoom Out">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M18 12H6"/></svg>
          </button>
          <div class="zoom-level text-center text-xs text-gray-400 px-2 min-w-[42px]">${Math.round(this.scale * 100)}%</div>
          <button onclick="window.flowCanvas.zoomIn()" class="w-7 h-7 flex items-center justify-center text-gray-300 hover:text-white hover:bg-gray-700 rounded" title="Zoom In">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 6v12m6-6H6"/></svg>
          </button>
          <div class="border-l border-gray-700 h-5 mx-0.5"></div>
          <button onclick="window.flowCanvas.fitToView()" class="w-7 h-7 flex items-center justify-center text-gray-300 hover:text-white hover:bg-gray-700 rounded" title="Fit to View">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 8V4m0 0h4M4 4l5 5m11-1V4m0 0h-4m4 0l-5 5M4 16v4m0 0h4m-4 0l5-5m11 5v-4m0 4h-4m4 0l-5-5"/></svg>
          </button>
          <button onclick="window.flowCanvas.resetView()" class="w-7 h-7 flex items-center justify-center text-gray-300 hover:text-white hover:bg-gray-700 rounded" title="Reset View">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 4v5h.582m15.356 2A8.001 8.001 0 004.582 9m0 0H9m11 11v-5h-.581m0 0a8.003 8.003 0 01-15.357-2m15.357 2H15"/></svg>
          </button>
          <div class="border-l border-gray-700 h-5 mx-0.5"></div>
          <button onclick="window.flowCanvas.toggleMinimap()" class="w-7 h-7 flex items-center justify-center text-gray-300 hover:text-white hover:bg-gray-700 rounded ${this.showMinimap ? 'bg-gray-700' : ''}" title="Toggle Minimap">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 20l-5.447-2.724A1 1 0 013 16.382V5.618a1 1 0 011.447-.894L9 7m0 13l6-3m-6 3V7m6 10l4.553 2.276A1 1 0 0021 18.382V7.618a1 1 0 00-.553-.894L15 4m0 13V4m0 0L9 7"/></svg>
          </button>
        </div>

        ${this.renderMinimap()}

        <div class="absolute bottom-3 left-3 text-xs text-gray-500 z-50">Drag canvas to pan • Press <kbd class="px-1 py-0.5 bg-gray-700 rounded text-gray-400">?</kbd> for shortcuts</div>
      </div>
    `

    window.flowCanvas = this
  }
}

const DraggableNode = {
  mounted() {
    this.el.addEventListener('dragstart', (e) => {
      e.dataTransfer.setData('application/node-type', this.el.dataset.nodeType)
      e.dataTransfer.effectAllowed = 'copy'
    })
  }
}

export { FlowCanvas, DraggableNode }
